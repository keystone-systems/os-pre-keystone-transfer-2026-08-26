"""QEMU + swtpm machine lifecycle with Secure Boot firmware and serial expect.

State per VM lives in vms/<name>/: disk.qcow2, OVMF_VARS.fd (starts in setup
mode), swtpm/ (TPM state), serial.sock, qemu.pid, swtpm.pid. Everything is
plain files so snapshots are directory copies.
"""

from __future__ import annotations

import hashlib
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from .config import VM, Fleet


def log(msg: str) -> None:
    print(f"[ksvm] {msg}", file=sys.stderr, flush=True)


def firmware_paths() -> tuple[Path, Path]:
    """Locate EDK2 Secure Boot code + empty vars template next to QEMU."""
    qemu = shutil.which("qemu-system-x86_64")
    if not qemu:
        raise SystemExit("qemu-system-x86_64 not found (enter the devenv shell)")
    share = Path(os.path.realpath(qemu)).parent.parent / "share" / "qemu"
    code = share / "edk2-x86_64-secure-code.fd"
    vars_template = share / "edk2-i386-vars.fd"
    if not code.exists() or not vars_template.exists():
        raise SystemExit(f"EDK2 Secure Boot firmware not found in {share}")
    return code, vars_template


def fleet_runtime(fleet: Fleet) -> Path:
    digest = hashlib.sha256(str(fleet.state_root).encode()).hexdigest()[:8]
    return Path(tempfile.gettempdir()) / f"ksvm-{digest}"


def ensure_vde(fleet: Fleet) -> Path:
    """Fleet LAN hub: a rootless vde_switch on a unix socket.

    QEMU's mcast socket LAN is dropped by host firewalls; vde traffic never
    leaves unix sockets.
    """
    runtime = fleet_runtime(fleet)
    runtime.mkdir(parents=True, exist_ok=True)
    sock = runtime / "vde.ctl"
    pidfile = runtime / "vde.pid"
    try:
        pid = int(pidfile.read_text().strip())
        if Path(f"/proc/{pid}").exists():
            return sock
    except (FileNotFoundError, ValueError):
        pass
    subprocess.run(
        ["vde_switch", "--sock", str(sock), "--daemon", "--pidfile", str(pidfile)],
        check=True,
    )
    log(f"fleet LAN switch started ({sock})")
    return sock


class Machine:
    def __init__(self, fleet: Fleet, vm: VM):
        self.fleet = fleet
        self.vm = vm
        self.state = fleet.state_root / vm.name
        # Unix socket paths are limited to ~108 chars; keep sockets in /tmp
        # keyed by the state root so parallel checkouts don't collide.
        digest = hashlib.sha256(str(fleet.state_root).encode()).hexdigest()[:8]
        self.runtime = Path(tempfile.gettempdir()) / f"ksvm-{digest}" / vm.name

    disk = property(lambda self: self.state / "disk.qcow2")
    ovmf_vars = property(lambda self: self.state / "OVMF_VARS.fd")
    serial_sock = property(lambda self: self.runtime / "serial.sock")
    qemu_pidfile = property(lambda self: self.state / "qemu.pid")
    swtpm_dir = property(lambda self: self.state / "swtpm")
    swtpm_sock = property(lambda self: self.runtime / "swtpm.sock")
    swtpm_pidfile = property(lambda self: self.state / "swtpm.pid")

    # -- state ---------------------------------------------------------------

    def ensure_state(self) -> None:
        self.state.mkdir(parents=True, exist_ok=True)
        if not self.disk.exists():
            log(f"{self.vm.name}: creating {self.vm.disk} disk")
            subprocess.run(
                ["qemu-img", "create", "-f", "qcow2", str(self.disk), self.vm.disk],
                check=True,
                capture_output=True,
            )
        if not self.ovmf_vars.exists():
            _, vars_template = firmware_paths()
            shutil.copy(vars_template, self.ovmf_vars)
            self.ovmf_vars.chmod(0o644)
        if not (self.swtpm_dir / "tpm2-00.permall").exists():
            self.swtpm_dir.mkdir(exist_ok=True)
            subprocess.run(
                ["swtpm_setup", "--tpmstate", str(self.swtpm_dir), "--tpm2", "--createek"],
                check=True,
                capture_output=True,
            )

    def destroy_state(self) -> None:
        self.stop(force=True)
        if self.state.exists():
            shutil.rmtree(self.state)
            log(f"{self.vm.name}: state deleted")

    # -- process management ----------------------------------------------------

    def _pid(self, pidfile: Path) -> int | None:
        try:
            pid = int(pidfile.read_text().strip())
        except (FileNotFoundError, ValueError):
            return None
        return pid if Path(f"/proc/{pid}").exists() else None

    def is_running(self) -> bool:
        return self._pid(self.qemu_pidfile) is not None

    def _start_swtpm(self) -> None:
        if self._pid(self.swtpm_pidfile):
            return
        self.runtime.mkdir(parents=True, exist_ok=True)
        self.swtpm_sock.unlink(missing_ok=True)
        subprocess.run(
            [
                "swtpm",
                "socket",
                "--tpmstate",
                f"dir={self.swtpm_dir}",
                "--ctrl",
                f"type=unixio,path={self.swtpm_sock}",
                "--tpm2",
                "--daemon",
                "--pid",
                f"file={self.swtpm_pidfile}",
            ],
            check=True,
        )
        for _ in range(50):
            if self.swtpm_sock.exists():
                return
            time.sleep(0.1)
        raise SystemExit(f"{self.vm.name}: swtpm socket never appeared")

    def start(self, cdrom: Path | None = None) -> None:
        if self.is_running():
            log(f"{self.vm.name}: already running")
            return
        self.ensure_state()
        self._start_swtpm()
        code, _ = firmware_paths()
        vm = self.vm
        args = [
            "qemu-system-x86_64",
            "-name",
            f"ksvm-{vm.name}",
            "-machine",
            "q35,smm=on",
            "-cpu",
            "host",
            "-enable-kvm",
            "-m",
            str(vm.memory),
            "-display",
            "none",
            "-daemonize",
            "-pidfile",
            str(self.qemu_pidfile),
            # Secure Boot capable firmware; vars start in setup mode.
            "-global",
            "driver=cfi.pflash01,property=secure,value=on",
            "-global",
            "ICH9-LPC.disable_s3=1",
            "-drive",
            f"if=pflash,format=raw,unit=0,readonly=on,file={code}",
            "-drive",
            f"if=pflash,format=raw,unit=1,file={self.ovmf_vars}",
            "-drive",
            f"file={self.disk},if=virtio,format=qcow2,cache=writeback,discard=unmap",
            # TPM 2.0 via swtpm.
            "-chardev",
            f"socket,id=chrtpm,path={self.swtpm_sock}",
            "-tpmdev",
            "emulator,id=tpm0,chardev=chrtpm",
            "-device",
            "tpm-crb,tpmdev=tpm0",
            # eth0: user-mode NIC (internet + host SSH port-forward).
            "-netdev",
            f"user,id=n1,hostfwd=tcp:127.0.0.1:{vm.ssh_port}-:22",
            "-device",
            f"virtio-net-pci,netdev=n1,mac={vm.user_mac}",
            # eth1: shared fleet LAN via vde_switch.
            "-netdev",
            f"vde,id=n2,sock={ensure_vde(self.fleet)}",
            "-device",
            f"virtio-net-pci,netdev=n2,mac={vm.lan_mac}",
            # Serial console on a unix socket for LUKS passphrase expect.
            "-serial",
            f"unix:{self.serial_sock},server=on,wait=off",
        ]
        if cdrom:
            args += ["-drive", f"file={cdrom},media=cdrom,readonly=on"]
        log(f"{self.vm.name}: starting qemu (ssh 127.0.0.1:{vm.ssh_port})")
        subprocess.run(args, check=True)

    def stop(self, force: bool = False, timeout: int = 60) -> None:
        pid = self._pid(self.qemu_pidfile)
        if pid:
            os.kill(pid, signal.SIGKILL if force else signal.SIGTERM)
            deadline = time.time() + timeout
            while Path(f"/proc/{pid}").exists() and time.time() < deadline:
                time.sleep(0.2)
            if Path(f"/proc/{pid}").exists():
                os.kill(pid, signal.SIGKILL)
            log(f"{self.vm.name}: qemu stopped")
        tpm_pid = self._pid(self.swtpm_pidfile)
        if tpm_pid:
            os.kill(tpm_pid, signal.SIGTERM)

    def wait_poweroff(self, timeout: int = 300) -> None:
        deadline = time.time() + timeout
        while time.time() < deadline:
            if not self.is_running():
                tpm_pid = self._pid(self.swtpm_pidfile)
                if tpm_pid:
                    os.kill(tpm_pid, signal.SIGTERM)
                return
            time.sleep(1)
        raise SystemExit(f"{self.vm.name}: did not power off within {timeout}s")

    # -- serial expect -----------------------------------------------------------

    def serial_expect(
        self,
        pattern: str,
        response: str | None = None,
        timeout: int = 300,
        quiet: bool = False,
    ) -> bool:
        """Wait for regex on the serial console; optionally answer it."""
        rx = re.compile(pattern.encode())
        deadline = time.time() + timeout
        buf = b""
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(2)
        try:
            while time.time() < deadline:
                try:
                    sock.connect(str(self.serial_sock))
                    break
                except (TimeoutError, ConnectionRefusedError, FileNotFoundError):
                    time.sleep(1)
            else:
                return False
            while time.time() < deadline:
                try:
                    chunk = sock.recv(4096)
                except TimeoutError:
                    continue
                if not chunk:
                    time.sleep(0.5)
                    continue
                buf += chunk
                if rx.search(buf):
                    if response is not None:
                        sock.sendall(response.encode())
                    if not quiet:
                        log(f"{self.vm.name}: matched serial pattern '{pattern}'")
                    return True
            return False
        finally:
            sock.close()

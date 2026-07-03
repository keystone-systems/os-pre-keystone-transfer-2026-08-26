"""Install and verification flows.

Install sequence per VM (fully automated):
  1. boot installer ISO, wait for SSH
  2. sbctl create-keys in the install environment
  3. nixos-anywhere --phases disko (LUKS formats with default password)
  4. seed /mnt/var/lib/sbctl so lanzaboote can sign during install
  5. nixos-anywhere --phases install, power off, restart without ISO
  6. boot A (Secure Boot setup mode): answer LUKS prompt over serial,
     keystone-provision-secure-boot enrolls sbctl keys, reboot
  7. boot B (Secure Boot user mode): answer LUKS prompt, keystone-enroll-tpm
     binds PCR 7, reboot
  8. boot C: no serial interaction — TPM auto-unlock proves itself, then
     Secure Boot + LUKS token assertions run.
"""

from __future__ import annotations

import contextlib
import json
import re
import socket
import subprocess
import threading
import time
from pathlib import Path

from . import sshutil
from .config import LUKS_DEFAULT_PASSWORD, VM, Fleet
from .qemu import Machine, log

LUKS_PROMPT = r"nter passphrase for disk"


def build_iso(fleet: Fleet, offline: bool = False) -> Path:
    attr = "installer-iso-offline" if offline else "installer-iso"
    log(f"building installer ISO (nix build .#{attr})")
    out_link = fleet.state_root / (".iso-offline" if offline else ".iso")
    fleet.state_root.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            "nix",
            "build",
            f"{fleet.flake}#{attr}",
            "--out-link",
            str(out_link),
        ],
        cwd=fleet.root,
        check=True,
    )
    isos = sorted((out_link / "iso").glob("*.iso"))
    if not isos:
        raise SystemExit("installer ISO build produced no .iso file")
    return isos[0]


class PromptAnswerer:
    """Answer LUKS passphrase prompts on the serial console until stopped.

    Holds one persistent connection: QEMU's socket chardev discards output
    while no client is attached, so reconnect gaps would eat the prompt. On
    (re)connect a newline is sent — a pending systemd-ask-password prompt
    treats it as an empty attempt and re-prompts.
    """

    def __init__(self, machine: Machine, password: str = LUKS_DEFAULT_PASSWORD):
        self.machine = machine
        self.password = password
        self.answered = 0
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._run, daemon=True)

    def _run(self) -> None:
        rx = re.compile(LUKS_PROMPT.encode())
        while not self._stop.is_set():
            sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            sock.settimeout(2)
            buf = b""
            try:
                sock.connect(str(self.machine.serial_sock))
                sock.sendall(b"\n")
                while not self._stop.is_set():
                    try:
                        chunk = sock.recv(4096)
                    except TimeoutError:
                        continue
                    if not chunk:
                        break  # QEMU went away (reboot/poweroff); reconnect
                    buf += chunk
                    if rx.search(buf):
                        sock.sendall(self.password.encode() + b"\n")
                        self.answered += 1
                        log(f"{self.machine.vm.name}: answered LUKS passphrase prompt")
                        buf = b""
            except OSError:
                pass
            finally:
                sock.close()
            self._stop.wait(1)

    def __enter__(self) -> PromptAnswerer:
        self._thread.start()
        return self

    def __exit__(self, *exc) -> None:
        self._stop.set()
        self._thread.join(timeout=20)


def _nixos_anywhere(fleet: Fleet, vm: VM, phases: str) -> None:
    log(f"{vm.name}: nixos-anywhere --phases {phases}")
    subprocess.run(
        [
            "nixos-anywhere",
            "--flake",
            f"{fleet.flake}#{vm.host}",
            "--target-host",
            "root@127.0.0.1",
            "--ssh-port",
            str(vm.ssh_port),
            "-i",
            str(sshutil.key_path(fleet)),
            "--ssh-option",
            "UserKnownHostsFile=/dev/null",
            "--ssh-option",
            "StrictHostKeyChecking=no",
            "--phases",
            phases,
        ],
        cwd=fleet.root,
        check=True,
    )


def _reboot(fleet: Fleet, vm: VM) -> None:
    sshutil.run(fleet, vm, "systemctl reboot", check=False, timeout=30)
    time.sleep(5)


def install(fleet: Fleet, vm: VM, iso: Path, via_iso: bool = False) -> None:
    machine = Machine(fleet, vm)
    how = "ks install from ISO" if via_iso else "nixos-anywhere"
    log(f"{vm.name}: === install starting (host output: {vm.host}, via {how}) ===")
    machine.destroy_state()
    machine.start(cdrom=iso)
    sshutil.wait_for_ssh(fleet, vm, timeout=600, label="installer SSH")

    if via_iso:
        # REQ-001.3: the end-user flow — the ISO's own `ks` CLI installs from
        # the embedded fleet repository (offline manifest, no network).
        sshutil.run(fleet, vm, f"ks install {vm.host} --yes", capture=False, timeout=1800)
    else:
        # Secure Boot keys must exist before lanzaboote signs at install time.
        sshutil.run(fleet, vm, "sbctl create-keys")
        _nixos_anywhere(fleet, vm, "disko")
        sshutil.run(fleet, vm, "mkdir -p /mnt/var/lib && cp -a /var/lib/sbctl /mnt/var/lib/")
        _nixos_anywhere(fleet, vm, "install")

    log(f"{vm.name}: install done; powering off and ejecting ISO")
    # Export the pool: an unexported pool keeps the installer's hostid and the
    # installed system refuses to import it at boot. The credstore mapping
    # holds the zvol open and blocks the export, so close it first. Poweroff
    # runs detached so the ssh session returns.
    result = sshutil.run(
        fleet,
        vm,
        "umount -R /mnt 2>/dev/null;"
        " cryptsetup close credstore 2>/dev/null;"
        " timeout 30 zpool export -a 2>/dev/null;"
        " if zpool list -H 2>/dev/null | grep -q .; then echo EXPORT_FAILED; fi;"
        " sync",
        check=False,
        timeout=120,
    )
    if "EXPORT_FAILED" in result.stdout:
        raise SystemExit(f"{vm.name}: zpool export failed; first boot would not import the pool")
    with contextlib.suppress(subprocess.TimeoutExpired):
        sshutil.run(fleet, vm, "poweroff", check=False, timeout=30)
    machine.wait_poweroff()

    # Boot A: Secure Boot still in setup mode; unlock with default password.
    machine.start()
    with PromptAnswerer(machine):
        sshutil.wait_for_ssh(fleet, vm, timeout=600, label="boot A (setup mode)")
        status = sshutil.run(fleet, vm, "bootctl status").stdout
        if "Secure Boot: disabled (setup)" not in status:
            raise SystemExit(f"{vm.name}: expected setup mode, got:\n{status}")
        sshutil.run(fleet, vm, "keystone-provision-secure-boot", timeout=120)
        _reboot(fleet, vm)

        # Boot B: Secure Boot enforcing; enroll TPM (PCR 7 now stable).
        sshutil.wait_for_ssh(fleet, vm, timeout=600, label="boot B (secure boot)")
        status = sshutil.run(fleet, vm, "bootctl status").stdout
        if "Secure Boot: enabled (user)" not in status:
            raise SystemExit(f"{vm.name}: Secure Boot not enabled after enrollment:\n{status}")
        sshutil.run(
            fleet,
            vm,
            f"PASSWORD={LUKS_DEFAULT_PASSWORD} keystone-enroll-tpm",
            timeout=180,
        )
    _reboot(fleet, vm)

    # Boot C: no serial answering — TPM must unlock the disk by itself.
    sshutil.wait_for_ssh(fleet, vm, timeout=600, label="boot C (TPM auto-unlock)")
    verify_host(fleet, vm)
    log(f"{vm.name}: === install complete: SB enabled, LUKS+TPM auto-unlock verified ===")


VERIFY_LUKS = r"""
set -eu
found=0
for dev in /dev/zvol/rpool/credstore \
           /dev/disk/by-partlabel/disk-root-root \
           /dev/disk/by-partlabel/disk-root-swap; do
  [ -e "$dev" ] || continue
  if cryptsetup isLuks "$dev" 2>/dev/null; then
    found=1
    cryptsetup luksDump "$dev" | grep -q systemd-tpm2 \
      || { echo "MISSING tpm2 token: $dev"; exit 1; }
    echo "tpm2 token ok: $dev"
  fi
done
[ "$found" = 1 ] || { echo "no LUKS devices found"; exit 1; }
"""


def verify_host(fleet: Fleet, vm: VM) -> None:
    status = sshutil.run(fleet, vm, "bootctl status").stdout
    if "Secure Boot: enabled (user)" not in status:
        raise SystemExit(f"{vm.name}: Secure Boot not enabled:\n{status}")
    log(f"{vm.name}: secure boot enabled (user mode)")

    sshutil.run(fleet, vm, VERIFY_LUKS)
    log(f"{vm.name}: all LUKS devices carry TPM2 tokens")

    root_src = sshutil.run(fleet, vm, "findmnt -n -o SOURCE /").stdout.strip()
    if root_src.startswith("rpool/crypt"):
        enc = sshutil.run(fleet, vm, "zfs get -H -o value encryption rpool/crypt").stdout.strip()
        if enc == "off":
            raise SystemExit(f"{vm.name}: rpool/crypt is not encrypted")
    elif root_src != "/dev/mapper/cryptroot":
        raise SystemExit(f"{vm.name}: root is not on an encrypted device: {root_src}")
    log(f"{vm.name}: root filesystem is encrypted ({root_src})")


def _headscale_authkey(fleet: Fleet, server: VM) -> str:
    sshutil.run(fleet, server, "headscale users create fleet", check=False)
    out = sshutil.run(
        fleet,
        server,
        "headscale preauthkeys create --user fleet --reusable --expiration 24h -o json",
    ).stdout.strip()
    parsed = json.loads(out.splitlines()[-1])
    return parsed["key"] if isinstance(parsed, dict) else parsed


def verify_fleet(fleet: Fleet) -> None:
    vms = list(fleet.vms.values())
    for vm in vms:
        if not Machine(fleet, vm).is_running():
            raise SystemExit(f"{vm.name} is not running — ksvm up {vm.name} first")
        sshutil.wait_for_ssh(fleet, vm, timeout=120)
        verify_host(fleet, vm)

    headscale_host = "server"
    server = fleet.vm(headscale_host)
    sshutil.run(fleet, server, "systemctl is-active headscale")
    authkey = _headscale_authkey(fleet, server)
    log(f"headscale preauth key issued via {headscale_host}")

    login_url = "http://192.168.100.1:8080"
    for vm in vms:
        state = sshutil.run(fleet, vm, "tailscale status", check=False)
        if "Logged out" in state.stdout or state.returncode != 0:
            log(f"{vm.name}: joining tailnet")
            sshutil.run(
                fleet,
                vm,
                f"tailscale up --login-server {login_url} --auth-key {authkey}",
                timeout=120,
            )

    ips = {}
    for vm in vms:
        deadline = time.time() + 60
        while time.time() < deadline:
            out = sshutil.run(fleet, vm, "tailscale ip -4", check=False).stdout.strip()
            if out:
                ips[vm.name] = out.splitlines()[0]
                break
            time.sleep(2)
        else:
            raise SystemExit(f"{vm.name}: never got a tailscale IP")
    log(f"tailscale IPs: {ips}")

    failures = []
    for src in vms:
        for dst in vms:
            if src.name == dst.name:
                continue
            ts = sshutil.run(
                fleet,
                src,
                f"tailscale ping --timeout 5s --c 5 {ips[dst.name]}",
                check=False,
                timeout=60,
            )
            icmp = sshutil.run(
                fleet,
                src,
                f"ping -c 2 -W 5 {ips[dst.name]}",
                check=False,
                timeout=30,
            )
            ok = ts.returncode == 0 and icmp.returncode == 0
            log(f"ping {src.name} -> {dst.name} ({ips[dst.name]}): {'ok' if ok else 'FAIL'}")
            if not ok:
                failures.append(f"{src.name}->{dst.name}: {ts.stdout} {ts.stderr} {icmp.stdout}")

    if failures:
        raise SystemExit("fleet mesh verification FAILED:\n" + "\n".join(failures))
    log("=== fleet verified: all three VMs ping one another over the tailnet, ===")
    log("=== every host has Secure Boot enabled and TPM-unlocked LUKS storage ===")

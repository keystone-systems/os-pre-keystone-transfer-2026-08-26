"""SSH helpers bound to the committed dev harness key and per-VM ports."""

from __future__ import annotations

import shutil
import subprocess
import time
from pathlib import Path

from .config import VM, Fleet
from .qemu import log


def key_path(fleet: Fleet) -> Path:
    """Runtime copy of the committed harness key with 0600 perms."""
    src = fleet.root / "harness" / "keys" / "harness_ed25519"
    dst = fleet.state_root / ".harness_key"
    fleet.state_root.mkdir(parents=True, exist_ok=True)
    if not dst.exists() or dst.read_bytes() != src.read_bytes():
        shutil.copy(src, dst)
    dst.chmod(0o600)
    return dst


def ssh_base(fleet: Fleet, vm: VM) -> list[str]:
    return [
        "ssh",
        "-p",
        str(vm.ssh_port),
        "-i",
        str(key_path(fleet)),
        "-o",
        "StrictHostKeyChecking=no",
        "-o",
        f"UserKnownHostsFile={fleet.state_root / '.known_hosts'}",
        "-o",
        "LogLevel=ERROR",
        "-o",
        "ConnectTimeout=5",
        "-o",
        "BatchMode=yes",
        "root@127.0.0.1",
    ]


def run(
    fleet: Fleet,
    vm: VM,
    command: str,
    check: bool = True,
    capture: bool = True,
    timeout: int = 300,
) -> subprocess.CompletedProcess:
    return subprocess.run(
        [*ssh_base(fleet, vm), command],
        check=check,
        capture_output=capture,
        text=True,
        timeout=timeout,
    )


def wait_for_ssh(fleet: Fleet, vm: VM, timeout: int = 600, label: str = "ssh") -> None:
    log(f"{vm.name}: waiting for {label} on port {vm.ssh_port}")
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            if run(fleet, vm, "true", check=False, timeout=15).returncode == 0:
                log(f"{vm.name}: {label} is up")
                return
        except subprocess.TimeoutExpired:
            pass
        time.sleep(3)
    raise SystemExit(f"{vm.name}: {label} not reachable within {timeout}s")

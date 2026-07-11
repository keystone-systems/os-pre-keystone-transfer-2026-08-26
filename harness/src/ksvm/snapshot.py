"""Whole-state snapshots: copy vms/<name>/ so downstream repos can build on
prepared images (disk + OVMF vars + TPM state travel together)."""

from __future__ import annotations

import shutil

from .config import VM, Fleet
from .qemu import Machine, log

IGNORE = shutil.ignore_patterns("*.sock", "*.pid")


def _snapdir(fleet: Fleet, tag: str):
    return fleet.state_root / ".snapshots" / tag


def snapshot(fleet: Fleet, tag: str, vms: list[VM]) -> None:
    dest = _snapdir(fleet, tag)
    if dest.exists():
        raise SystemExit(f"snapshot '{tag}' already exists")
    for vm in vms:
        machine = Machine(fleet, vm)
        if machine.is_running():
            raise SystemExit(f"{vm.name} is running — ksvm down {vm.name} first")
        if not machine.state.exists():
            raise SystemExit(f"{vm.name} has no state to snapshot")
        shutil.copytree(machine.state, dest / vm.name, ignore=IGNORE)
        log(f"{vm.name}: snapshotted to {dest / vm.name}")


def restore(fleet: Fleet, tag: str, vms: list[VM]) -> None:
    src = _snapdir(fleet, tag)
    if not src.exists():
        raise SystemExit(f"snapshot '{tag}' not found")
    for vm in vms:
        if not (src / vm.name).exists():
            raise SystemExit(f"snapshot '{tag}' has no state for {vm.name}")
        machine = Machine(fleet, vm)
        machine.stop(force=True)
        if machine.state.exists():
            shutil.rmtree(machine.state)
        shutil.copytree(src / vm.name, machine.state)
        log(f"{vm.name}: restored from snapshot '{tag}'")


def list_snapshots(fleet: Fleet) -> None:
    base = fleet.state_root / ".snapshots"
    if not base.exists():
        print("(no snapshots)")
        return
    for tag in sorted(base.iterdir()):
        members = ", ".join(sorted(p.name for p in tag.iterdir()))
        print(f"{tag.name}: {members}")

"""ksvm — Keystone VM harness CLI."""

from __future__ import annotations

import argparse
import os

from . import config, flows, snapshot, sshutil
from .qemu import Machine


def main() -> None:
    parser = argparse.ArgumentParser(prog="ksvm", description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    for name, helptext in [
        ("up", "start VMs (without install media)"),
        ("down", "stop VMs"),
        ("install", "full automated install: ISO, nixos-anywhere, secure boot, TPM"),
        ("destroy", "stop VMs and delete their state"),
    ]:
        p = sub.add_parser(name, help=helptext)
        p.add_argument("vms", nargs="*", help="VM names (default: all)")
        if name == "install":
            p.add_argument(
                "--via-iso",
                action="store_true",
                help="install with `ks install` from the offline ISO instead of nixos-anywhere",
            )

    sub.add_parser("status", help="show fleet status")
    sub.add_parser("verify", help="verify security posture and tailnet mesh pings")

    p = sub.add_parser("ssh", help="SSH into a VM")
    p.add_argument("vm")
    p.add_argument("cmd", nargs=argparse.REMAINDER, help="optional command")

    p = sub.add_parser("snapshot", help="snapshot stopped VM state")
    p.add_argument("tag")
    p.add_argument("vms", nargs="*")
    p = sub.add_parser("restore", help="restore VM state from a snapshot")
    p.add_argument("tag")
    p.add_argument("vms", nargs="*")
    sub.add_parser("snapshots", help="list snapshots")

    args = parser.parse_args()
    fleet = config.load()

    match args.command:
        case "up":
            for vm in fleet.select(args.vms):
                Machine(fleet, vm).start()
        case "down":
            for vm in fleet.select(args.vms):
                Machine(fleet, vm).stop()
        case "destroy":
            for vm in fleet.select(args.vms):
                Machine(fleet, vm).destroy_state()
        case "status":
            for vm in fleet.vms.values():
                machine = Machine(fleet, vm)
                state = (
                    "running"
                    if machine.is_running()
                    else ("stopped" if machine.state.exists() else "absent")
                )
                print(f"{vm.name:14} {state:8} ssh=127.0.0.1:{vm.ssh_port} flake={vm.host}")
        case "install":
            iso = flows.build_iso(fleet, offline=args.via_iso)
            for vm in fleet.select(args.vms):
                flows.install(fleet, vm, iso, via_iso=args.via_iso)
        case "verify":
            flows.verify_fleet(fleet)
        case "ssh":
            vm = fleet.vm(args.vm)
            argv = [*sshutil.ssh_base(fleet, vm), *args.cmd]
            os.execvp("ssh", argv)
        case "snapshot":
            snapshot.snapshot(fleet, args.tag, fleet.select(args.vms))
        case "restore":
            snapshot.restore(fleet, args.tag, fleet.select(args.vms))
        case "snapshots":
            snapshot.list_snapshots(fleet)

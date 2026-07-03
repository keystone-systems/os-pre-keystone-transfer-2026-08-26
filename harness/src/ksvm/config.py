"""Fleet declaration: vms.yaml maps flake host outputs onto QEMU VMs."""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

import yaml

BASE_SSH_PORT = 22260
MCAST_LAN = "230.0.0.1:23511"
LUKS_DEFAULT_PASSWORD = "keystone"


@dataclass
class VM:
    name: str
    host: str  # flake nixosConfigurations attribute
    index: int  # stable ordinal: ssh port, MAC, LAN address
    memory: int = 2048
    disk: str = "20G"
    ssh_port: int = 0

    def __post_init__(self) -> None:
        if not self.ssh_port:
            self.ssh_port = BASE_SSH_PORT + self.index

    @property
    def user_mac(self) -> str:
        return f"52:54:00:4b:53:{self.index:02x}"

    @property
    def lan_mac(self) -> str:
        return f"52:54:00:4b:54:{self.index:02x}"


@dataclass
class Fleet:
    flake: str
    vms: dict[str, VM]
    root: Path  # repo root (directory containing vms.yaml's parent)
    mcast: str = MCAST_LAN
    extra: dict = field(default_factory=dict)

    @property
    def state_root(self) -> Path:
        return self.root / "vms"

    def vm(self, name: str) -> VM:
        if name not in self.vms:
            raise SystemExit(f"unknown VM '{name}' (declared: {', '.join(self.vms)})")
        return self.vms[name]

    def select(self, names: list[str]) -> list[VM]:
        return [self.vm(n) for n in names] if names else list(self.vms.values())


def load(path: Path | None = None) -> Fleet:
    path = path or find_config()
    data = yaml.safe_load(path.read_text())
    vms = {}
    for index, (name, spec) in enumerate(sorted((data.get("vms") or {}).items()), start=1):
        spec = spec or {}
        vms[name] = VM(
            name=name,
            host=spec.get("host", name),
            index=index,
            memory=int(spec.get("memory", 2048)),
            disk=str(spec.get("disk", "20G")),
            ssh_port=int(spec.get("ssh_port", 0)),
        )
    return Fleet(
        flake=data.get("flake", "."),
        vms=vms,
        root=path.parent.parent if path.parent.name == "harness" else path.parent,
        mcast=data.get("lan", {}).get("mcast", MCAST_LAN) if data.get("lan") else MCAST_LAN,
    )


def find_config() -> Path:
    cur = Path.cwd()
    for base in [cur, *cur.parents]:
        for candidate in (base / "harness" / "vms.yaml", base / "vms.yaml"):
            if candidate.exists():
                return candidate
    raise SystemExit("vms.yaml not found (looked in ./ and harness/ up the tree)")

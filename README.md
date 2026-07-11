# Keystone OS

Declarative, secure configuration-as-code operating system for homelab
fleets: full-disk encryption, Secure Boot, and TPM unlock by default, with
Headscale/Tailscale fleet networking.

## Start here

- Quick start: `docs/documentation/getting-started/quick-start.md`
- Installation flow: `docs/documentation/installation.md`
- Mission: `docs/mission.md`
- Requirements: `docs/requirements/`
- Architecture: `docs/architecture.md`
- Contribution path: `CONTRIBUTING.md`
- Agent context: `AGENTS.md`

## Layout

- `flake.nix` — modules, `lib.mkFleet`, `templates.default`, installer ISOs.
- `modules/` — storage (LUKS+ZFS / LUKS+ext4), Secure Boot, TPM, headscale,
  tailscale.
- `templates/default/` — starter fleet repository (`nix flake init -t`).
- `harness/` — `ksvm`, the QEMU VM harness that verifies the full install and
  fleet-mesh path (`ksvm install && ksvm verify` inside the devenv shell).

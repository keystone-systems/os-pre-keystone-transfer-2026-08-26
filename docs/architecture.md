# Architecture

## Current structure

- `flake.nix` — single entry point. Pins nixos-25.05, disko, and lanzaboote;
  exports `nixosModules.default`, `lib.mkFleet`, `templates.default`, the dev
  fleet's `nixosConfigurations`, and installer ISO packages.
- `modules/` — the Keystone NixOS modules: option surface (`default.nix`),
  host-type presets, disko storage layouts (LUKS+ZFS credstore, LUKS+ext4),
  Secure Boot (lanzaboote + sbctl), TPM enrollment, headscale, tailscale.
- `lib/` — `mkFleet` turns a `fleet.nix` + `hosts/` directory into
  `nixosConfigurations` and ISO outputs; `installer-iso.nix` is the install
  media profile.
- `templates/default/` — the user-facing fleet starter (REQ-001.2). The dev
  fleet dogfoods it directly.
- `harness/` — `ksvm`, a uv-managed Python CLI that maps flake host outputs
  onto QEMU VMs (swtpm TPM2, EDK2 Secure Boot firmware, mcast fleet LAN) and
  drives fully automated installs and fleet verification (REQ-001.1).
- `docs/` — mission, requirements, and user documentation.

## Planned structure

- `ks` CLI on the installer ISO (`ks install HOSTNAME`) and custom ISO builds
  embedding the user's fleet repository (REQ-001.3).
- Published standard ISO on GitHub Releases.
- Snapshot reuse by sibling repos (e.g. keystone-desktop) building on
  harness-prepared VM images.

## Mission fit

The three starter hosts map one-to-one onto the mission's install types
(server, workstation, laptop/thin client). Full-disk encryption, Secure Boot,
and TPM unlock are defaults in `modules/`, not opt-ins, and the harness
verifies them plus Headscale/Tailscale fleet connectivity end-to-end —
matching the mission success criteria in `docs/mission.md`.

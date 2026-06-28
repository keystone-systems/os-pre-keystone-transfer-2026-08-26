# REQ-001: Project foundation

## Overview

Keystone OS exists to give homelab enthusiasts a declarative, secure configuration-as-code operating system foundation. This first requirement defines the observable foundation outcome: a small VM fleet that can be installed, unlocked securely, and verified as network-connected.

## Requirements

### REQ-001.1: Iteration Friendly Development Three-node secure VM fleet

1. Keystone OS MUST provide a verification path, using a VM test harness, that creates and installs three VM roles—server, workstation, and laptop/thin client—with full-disk encryption, Secure Boot, and TPM unlock, and verifies through Headscale/Tailscale that all three VMs can see and communicate with one another on the same network.

### REQ-001.2: Keystone configuration repository starter template

1. Keystone OS MUST export a starter template for a user-owned Keystone configuration repository that includes a shared global fleet configuration file and three host declarations where server, workstation, and laptop are both the host names and their declared host types.
2. Users SHOULD change each starter host name to match their chosen hostname while preserving the host's declared type.

### REQ-001.3: Keystone installation ISO flow

1. The starter template MUST define an ISO output that uses the user repository's shared global fleet settings.
2. The starter template MUST define an offline ISO build output that includes the inputs needed to install without network access during the install flow.
3. Keystone OS SHOULD publish a standard bootable ISO on GitHub Releases for users who want to get started without installing Nix on the current machine or later test a desktop version provided by the Keystone Desktop flake.
4. Keystone OS installation documentation MUST define a flow where the user boots the standard ISO, creates or updates their Keystone configuration repository, pushes that repository to origin, builds a custom ISO containing that configured repository, and runs `ks install HOSTNAME` from the custom ISO.
5. `docs/documentation/getting-started/quick-start.md` SHOULD explain how a user gets started with Keystone OS.

## Verification

- Primary path: VM test harness.
- Template export check: `templates.default` exists and points to the starter template.
- Template layout check: the starter template contains `fleet.nix`, `hosts/server/`, `hosts/workstation/`, and `hosts/laptop/`.
- Host type check: the `server`, `workstation`, and `laptop` starter host declarations use matching host names and host type values.
- Host rename guidance check: the template tells users to rename each starter host to their chosen hostname while preserving its declared host type.
- Secure Boot dependency contract: the foundation path treats `lanzaboote` as required for Secure Boot signing/provisioning alongside TPM-capable VM dependencies.
- ISO output check: the starter template exposes user-configured ISO and offline ISO build outputs that use values from `fleet.nix`.
- Standard ISO release check: Keystone OS documents the standard bootable ISO as a GitHub Releases download for users who want to get started without installing Nix locally or later test Keystone Desktop.
- Install flow documentation check: Keystone OS installation documentation describes standard ISO boot, user configuration pushed to origin, custom ISO build containing that configured repository, and `ks install HOSTNAME`.
- Quick-start documentation check: `docs/documentation/getting-started/quick-start.md` explains how a user gets started with Keystone OS.
- Mission KPI: none — KPI work is intentionally deferred to `project_kpi/create`.
- External links: none — no external evidence links have been established yet.

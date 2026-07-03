# Installation flow

This is the full Keystone OS install flow (REQ-001.3): standard ISO boot →
fleet repository → custom ISO → `ks install HOSTNAME`.

## Overview

1. **Boot the standard ISO** from
   [GitHub Releases](https://github.com/keystone-systems/os/releases). It is
   a minimal NixOS environment with Nix, git, and the Keystone tooling.
2. **Create or update your Keystone configuration repository** from the
   starter template (`nix flake init -t github:keystone-systems/os`), set your
   SSH keys in `fleet.nix`, and rename hosts to your chosen hostnames while
   keeping each host's declared type.
3. **Push the repository to origin.** The repository is the canonical fleet
   definition; installs always flow from it.
4. **Build a custom ISO containing your configured repository**:
   `nix build <your-flake>#installer-iso` (or `#installer-iso-offline` to
   embed host closures for network-free installs).
5. **Boot the custom ISO on the target machine and run `ks install HOSTNAME`.**

## What `ks install HOSTNAME` does

1. Generates Secure Boot signing keys (`sbctl create-keys`) so lanzaboote can
   sign the boot chain during installation.
2. Partitions and formats the disk with disko using the host's declared
   layout — LUKS+ZFS (credstore pattern) for server/workstation types,
   LUKS+ext4 for laptops. Volumes are formatted with the well-known default
   password `keystone` so installation is non-interactive.
3. Installs the system (`nixos-install`) and seeds the Secure Boot keys into
   `/var/lib/sbctl` on the target.

## First boots: Secure Boot and TPM enrollment order

The order below is not arbitrary — the TPM token binds PCR 7, which measures
Secure Boot policy, so enrollment must happen after Secure Boot is active.

- **Boot 1 (firmware in setup mode).** Unlock with the default password
  `keystone` when prompted. Run `sudo keystone-provision-secure-boot` to
  enroll the generated keys into firmware, then reboot.
- **Boot 2 (Secure Boot enabled, user mode).** Unlock with the default
  password once more. Verify with `bootctl status` ("Secure Boot: enabled
  (user)"), then run `sudo keystone-enroll-tpm` and reboot.
- **Boot 3.** The disk unlocks automatically via the TPM. Replace the default
  password on each LUKS volume: `sudo cryptsetup luksChangeKey <device>`.

On machines whose firmware is not in setup mode, put it there from the UEFI
settings ("erase/clear Secure Boot keys") before boot 1.

## Joining the fleet mesh

The host named in `fleet.nix` under `headscale.host` runs the coordination
server. On it, create a user and a preauth key:

```sh
sudo headscale users create fleet
sudo headscale preauthkeys create --user <id> --reusable --expiration 24h
```

On every host:

```sh
sudo tailscale up --login-server <fleet.headscale.url> --auth-key <key>
```

Verify connectivity with `tailscale ping <peer>`.

## Verified path

The VM harness (`harness/`, `ksvm install && ksvm verify`) exercises exactly
this flow end-to-end on every change: three VMs with swtpm TPM2 and Secure
Boot firmware install from the ISO, provision keys, enroll TPMs, reboot with
automatic unlock, and ping one another over the tailnet.

# Quick start

Keystone OS turns a small git repository into a fleet of encrypted,
Secure-Boot-signed NixOS machines. This page gets you from nothing to your
first installed host.

## 1. Get the standard installer ISO

Download the standard bootable ISO from
[GitHub Releases](https://github.com/keystone-systems/os/releases) and write
it to a USB drive. You do not need Nix installed on your current machine —
the ISO carries everything, and also lets you try the desktop provided by the
Keystone Desktop flake later.

If you already run Nix, you can build the ISO yourself instead:

```sh
nix build github:keystone-systems/os#installer-iso
```

## 2. Create your fleet repository

Initialize your own configuration repository from the starter template:

```sh
mkdir my-fleet && cd my-fleet
nix flake init -t github:keystone-systems/os
git init && git add -A
```

The template contains:

- `fleet.nix` — shared global fleet settings (time zone, SSH keys, headscale).
- `hosts/server/`, `hosts/workstation/`, `hosts/laptop/` — three host
  declarations whose names match their host types.

Edit `fleet.nix` and add your SSH public key. Rename each host directory to
your chosen hostname, keeping its declared `keystone.hostType` (see the
template README).

## 3. Push your repository to origin

```sh
git commit -m "init fleet"
git remote add origin <your-git-remote>
git push -u origin main
```

Your repository is the single source of truth for the fleet.

## 4. Build your custom ISO

Boot the standard ISO (or use any machine with Nix) and build the installer
that contains your configured repository:

```sh
nix build <your-fleet-flake>#installer-iso
```

For installs without network access, build the offline variant, which embeds
each host's system closure:

```sh
nix build <your-fleet-flake>#installer-iso-offline
```

## 5. Install a host

Boot the custom ISO on the target machine and run:

```sh
ks install HOSTNAME
```

The installer partitions the disk (full-disk encryption on by default),
installs the signed system, and provisions Secure Boot keys. After the first
boot enable TPM auto-unlock:

```sh
sudo keystone-enroll-tpm
```

Repeat for each host. Once your headscale host is up, join every machine to
the fleet mesh:

```sh
sudo tailscale up --login-server <fleet.headscale.url> --auth-key <key>
```

See `docs/documentation/installation.md` for the full flow, including how
Secure Boot setup mode and TPM enrollment order work.

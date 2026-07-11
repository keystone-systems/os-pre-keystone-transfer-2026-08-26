# Keystone fleet starter

This repository declares your fleet: shared settings in `fleet.nix`, one
directory per host under `hosts/`.

## Layout

- `fleet.nix` — global fleet configuration (time zone, SSH keys, headscale).
- `hosts/server/` — host named `server`, host type `server` (ZFS).
- `hosts/workstation/` — host named `workstation`, host type `workstation` (ZFS).
- `hosts/laptop/` — host named `laptop`, host type `laptop` (ext4, hibernation).

## Renaming hosts

The starter host names match their host types. Rename each host directory to
your chosen hostname, but keep its declared `keystone.hostType` — the type
drives storage layout and fleet-role defaults. For example, to name your
server `atlas`:

```sh
git mv hosts/server hosts/atlas
```

`hosts/atlas/default.nix` should keep `keystone.hostType = "server";`.

## Building

- `nix build .#installer-iso` — installer ISO with your fleet's SSH keys.
- `nix build .#installer-iso-offline` — installer ISO that also embeds every
  host's system closure for network-free installs.
- `nix build .#nixosConfigurations.server.config.system.build.toplevel` —
  build a host system.

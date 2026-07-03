# Keystone installer ISO: minimal NixOS installation media reachable by the
# fleet's SSH keys, carrying the `ks` installer CLI and (for custom ISOs)
# the user's fleet repository at /etc/keystone/fleet.
{
  lib,
  pkgs,
  fleet,
  fleetSource ? null,
  modulesPath,
  ...
}:
let
  ks = pkgs.writeShellApplication {
    name = "ks";
    runtimeInputs = [
      pkgs.sbctl
      pkgs.nix
    ];
    text = ''
      usage() {
        echo "usage: ks install HOSTNAME [--flake URI] [--yes]" >&2
        exit 1
      }

      [ "$#" -ge 2 ] || usage
      [ "$1" = "install" ] || usage
      hostname="$2"
      shift 2

      flake="/etc/keystone/fleet"
      assume_yes=0
      while [ "$#" -gt 0 ]; do
        case "$1" in
          --flake) flake="$2"; shift 2 ;;
          --yes) assume_yes=1; shift ;;
          *) usage ;;
        esac
      done

      manifest="/etc/keystone/hosts/$hostname"
      if [ -d "$manifest" ]; then
        # Offline ISO: prebuilt store paths, no evaluation needed.
        format_script="$(cat "$manifest/disko-format")"
        system="$(cat "$manifest/toplevel")"
      else
        [ -e "$flake" ] || {
          echo "error: no fleet repo at $flake (build a custom ISO or pass --flake)" >&2
          exit 1
        }
        echo "Building $hostname from $flake ..."
        format_script="$(nix build --no-link --print-out-paths \
          "$flake#nixosConfigurations.$hostname.config.system.build.diskoScript")"
        system="$(nix build --no-link --print-out-paths \
          "$flake#nixosConfigurations.$hostname.config.system.build.toplevel")"
      fi

      if [ "$assume_yes" != 1 ]; then
        echo "About to DESTROY all data on the disks declared for '$hostname'."
        read -rp "Type the hostname to continue: " confirm
        [ "$confirm" = "$hostname" ] || { echo "aborted"; exit 1; }
      fi

      echo "[1/4] Generating Secure Boot signing keys..."
      [ -f /var/lib/sbctl/keys/db/db.pem ] || sbctl create-keys

      echo "[2/4] Partitioning and formatting (disko)..."
      "$format_script"

      echo "[3/4] Seeding Secure Boot keys into the target..."
      mkdir -p /mnt/var/lib
      cp -a /var/lib/sbctl /mnt/var/lib/

      echo "[4/4] Installing system..."
      nixos-install --system "$system" --no-root-passwd --no-channel-copy

      # Unexported pools keep the installer's hostid and refuse to import on
      # the installed system's first boot. The credstore mapping holds the
      # zvol open and would block the export.
      umount -R /mnt 2>/dev/null || true
      cryptsetup close credstore 2>/dev/null || true
      zpool export -a 2>/dev/null || true

      cat <<'EOF'
      Install complete. Next steps:
        1. reboot (unlock with the default password "keystone")
        2. sudo keystone-provision-secure-boot && sudo reboot
        3. sudo keystone-enroll-tpm && sudo reboot   # unlocks via TPM from now on
        4. replace the default password: cryptsetup luksChangeKey <device>
      EOF
    '';
  };
in
{
  imports = [
    (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
  ];

  users.users.root.openssh.authorizedKeys.keys = fleet.sshAuthorizedKeys;

  services.openssh.enable = true;
  services.openssh.settings.PermitRootLogin = lib.mkForce "prohibit-password";

  environment.systemPackages = [
    pkgs.sbctl
    ks
  ];

  # Custom ISOs carry the user's fleet repository (REQ-001.3.4).
  environment.etc."keystone/fleet" = lib.mkIf (fleetSource != null) {
    source = fleetSource;
  };

  # disko needs ZFS userland when formatting zfs host layouts.
  boot.supportedFilesystems = [ "zfs" ];

  # Keep the install console reachable over serial (VMs, headless servers).
  boot.kernelParams = [
    "console=tty0"
    "console=ttyS0,115200"
  ];

  networking.hostName = "keystone-installer";
  system.stateVersion = lib.mkDefault "25.05";
}

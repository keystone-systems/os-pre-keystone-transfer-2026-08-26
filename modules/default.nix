# Keystone OS core module: option surface and fleet-wide base config.
#
# REQ-001: single place that wires host type, storage, Secure Boot, TPM,
# and fleet settings together. Kept intentionally small — see
# docs/requirements/REQ-001-project-foundation.md.
{
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.keystone;
in
{
  imports = [
    ./host-types.nix
    ./storage.nix
    ./secure-boot.nix
    ./tpm.nix
    ./headscale.nix
    ./tailscale.nix
  ];

  options.keystone = {
    hostType = mkOption {
      type = types.enum [
        "server"
        "workstation"
        "laptop"
      ];
      description = "Role of this host in the fleet. Drives storage and service defaults.";
    };

    storage = {
      device = mkOption {
        type = types.str;
        default = "/dev/vda";
        description = "Disk to install to (single-disk layouts only in v1).";
      };
      type = mkOption {
        type = types.enum [
          "zfs"
          "ext4"
        ];
        description = "Filesystem layout. Defaulted by hostType (zfs for server/workstation, ext4 for laptop).";
      };
      espSize = mkOption {
        type = types.str;
        default = "512M";
      };
      swapSize = mkOption {
        type = types.str;
        default = "";
        description = "Swap partition size, e.g. \"2G\". Empty disables swap.";
      };
      credstoreSize = mkOption {
        type = types.str;
        default = "100M";
        description = "Size of the LUKS credstore zvol holding the ZFS encryption key (zfs layouts).";
      };
      hibernate = mkOption {
        type = types.bool;
        default = false;
        description = "Persistent encrypted swap + resume support (requires swapSize, ext4 layout).";
      };
    };

    secureBoot.enable = mkOption {
      type = types.bool;
      default = true;
      description = "UEFI Secure Boot via lanzaboote, keys managed with sbctl.";
    };

    tpm = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "TPM2 auto-unlock of the LUKS credstore/root (systemd-cryptenroll).";
      };
      pcrs = mkOption {
        type = types.listOf types.int;
        default = [ 7 ];
        description = "PCRs the LUKS TPM2 token is bound to. PCR 7 = Secure Boot policy.";
      };
    };

    fleet = {
      timeZone = mkOption {
        type = types.str;
        default = "UTC";
      };
      sshAuthorizedKeys = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "SSH public keys with root access on every fleet host and the installer ISO.";
      };
      headscale = {
        host = mkOption {
          type = types.str;
          default = "server";
          description = "Hostname of the fleet member that runs the Headscale coordination server.";
        };
        url = mkOption {
          type = types.str;
          default = "http://192.168.100.1:8080";
          description = "Login server URL tailscale clients use to join the fleet.";
        };
      };
    };
  };

  config = {
    assertions = [
      {
        assertion = cfg.tpm.enable -> cfg.secureBoot.enable;
        message = "keystone.tpm binds PCR 7 (Secure Boot policy); enable keystone.secureBoot too.";
      }
      {
        assertion = cfg.storage.hibernate -> (cfg.storage.type == "ext4" && cfg.storage.swapSize != "");
        message = "keystone.storage.hibernate requires the ext4 layout and a non-empty swapSize.";
      }
    ];

    time.timeZone = cfg.fleet.timeZone;

    services.openssh.enable = true;
    users.users.root.openssh.authorizedKeys.keys = cfg.fleet.sshAuthorizedKeys;

    # ZFS requires a stable hostId; derive one from the hostname.
    networking.hostId = mkDefault (
      builtins.substring 0 8 (builtins.hashString "sha256" config.networking.hostName)
    );
    networking.firewall.enable = true;

    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    # Last console= wins /dev/console: keep the LUKS passphrase prompt on the
    # serial port so the harness (and headless servers) can answer it.
    boot.kernelParams = [
      "console=tty0"
      "console=ttyS0,115200"
    ];

    system.stateVersion = mkDefault "25.05";
  };
}

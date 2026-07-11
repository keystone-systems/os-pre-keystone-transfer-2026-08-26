# UEFI Secure Boot via lanzaboote, keys managed with sbctl.
# Ported from the deprecated ncrmro/keystone secure-boot module.
#
# Keys live in /var/lib/sbctl. They must exist before lanzaboote signs the
# boot chain at install time — the installer/harness seeds them (see
# harness/) or the activation script below generates them on first switch.
# `keystone-provision-secure-boot` enrolls them into firmware from setup mode.
{
  lib,
  config,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.keystone.secureBoot;

  provisionScript = pkgs.writeShellApplication {
    name = "keystone-provision-secure-boot";
    runtimeInputs = [ pkgs.sbctl ];
    text = ''
      setup_mode_var=/sys/firmware/efi/efivars/SetupMode-8be4df61-93ca-11d2-aa0d-00e098032b8c
      if [ ! -f "$setup_mode_var" ]; then
        echo "error: SetupMode EFI variable not found (not UEFI?)" >&2
        exit 2
      fi
      setup_mode="$(od --address-radix=n --format=u1 "$setup_mode_var" | awk '{print $NF}')"
      if [ "$setup_mode" != "1" ]; then
        echo "Firmware is not in setup mode (SetupMode=$setup_mode); nothing to do."
        exit 0
      fi

      if [ ! -f /var/lib/sbctl/keys/db/db.pem ]; then
        echo "Generating Secure Boot keys..."
        sbctl create-keys
      fi

      echo "Enrolling Secure Boot keys into firmware..."
      sbctl enroll-keys --yes-this-might-brick-my-machine
      echo "Keys enrolled. Reboot to activate Secure Boot (user mode)."
    '';
  };
in
{
  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = config.boot.loader.efi.canTouchEfiVariables;
        message = "Secure Boot requires EFI variables access (boot.loader.efi.canTouchEfiVariables)";
      }
    ];

    environment.systemPackages = [
      pkgs.sbctl
      provisionScript
    ];

    boot.lanzaboote = {
      enable = true;
      pkiBundle = "/var/lib/sbctl";
    };

    # lanzaboote replaces systemd-boot.
    boot.loader.systemd-boot.enable = mkForce false;

    # Fallback so lanzaboote can always sign: ensure keys exist by activation.
    system.activationScripts.keystoneSecureBootKeys = {
      text = ''
        if [ ! -f /var/lib/sbctl/keys/db/db.pem ]; then
          echo "[keystone] generating Secure Boot keys..."
          ${pkgs.sbctl}/bin/sbctl create-keys || true
        fi
      '';
      deps = [ ];
    };
  };
}

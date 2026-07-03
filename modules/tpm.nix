# TPM2 LUKS enrollment. Ported from the deprecated ncrmro/keystone tpm
# module, reduced to a single enrollment command.
#
# Until enrollment runs, the disk unlocks with the publicly-known default
# password "keystone" (crypttab falls back to a passphrase prompt). Enrollment
# must happen on a boot where Secure Boot is already enabled (user mode):
# the token binds PCR 7, which changes when Secure Boot state changes.
{
  lib,
  config,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.keystone.tpm;

  storageCfg = config.keystone.storage;

  # Every LUKS volume that prompts at boot must carry a TPM2 token.
  luksDevices =
    if storageCfg.type == "zfs" then
      [ "/dev/zvol/rpool/credstore" ]
    else
      [ "/dev/disk/by-partlabel/disk-root-root" ]
      ++ optional (storageCfg.hibernate && storageCfg.swapSize != "")
        "/dev/disk/by-partlabel/disk-root-swap";

  pcrString = concatStringsSep "," (map toString cfg.pcrs);

  enrollScript = pkgs.writeShellApplication {
    name = "keystone-enroll-tpm";
    runtimeInputs = [
      pkgs.cryptsetup
      config.systemd.package
    ];
    text = ''
      if ! bootctl status 2>/dev/null | grep -q "Secure Boot: enabled (user)"; then
        echo "error: Secure Boot is not enabled in user mode; enroll would bind wrong PCR 7 values" >&2
        exit 1
      fi

      devices=(${concatStringsSep " " luksDevices})
      # PASSWORD env (or interactive prompt) supplies the current passphrase.
      for device in "''${devices[@]}"; do
        systemd-cryptenroll "$device" \
          --tpm2-device=auto \
          --tpm2-pcrs=${pcrString} \
          --wipe-slot=tpm2
        cryptsetup luksDump "$device" | grep -q systemd-tpm2
        echo "TPM2 token enrolled on $device (PCRs ${pcrString})."
      done
      echo "Reboot to verify automatic unlock, then replace the default password with"
      echo "cryptsetup luksChangeKey on each device."
    '';
  };
in
{
  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = all (pcr: pcr >= 0 && pcr <= 23) cfg.pcrs;
        message = "keystone.tpm.pcrs values must be in the range 0-23";
      }
    ];

    security.tpm2.enable = true;
    boot.initrd.availableKernelModules = [
      "tpm_tis"
      "tpm_crb"
    ];

    environment.systemPackages = [ enrollScript ];
  };
}

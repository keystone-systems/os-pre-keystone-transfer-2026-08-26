# Disk layout and encryption via disko. Ported from the deprecated
# ncrmro/keystone storage module, reduced to single-disk layouts.
#
# zfs:  GPT [ESP | zfs] → rpool with a LUKS-encrypted credstore zvol holding
#       the raw key for the natively-encrypted rpool/crypt dataset tree.
#       TPM unlock targets the credstore LUKS volume.
# ext4: GPT [ESP | LUKS(ext4) | swap] — TPM unlock targets the root volume.
#
# Both start with the publicly-known LUKS password "keystone" so installs are
# fully automatable; TPM enrollment (modules/tpm.nix) replaces it as the
# unlock path. See the enrollment warning in tpm.nix.
{
  lib,
  config,
  pkgs,
  utils,
  ...
}:
with lib;
let
  cfg = config.keystone.storage;
  keystoneCfg = config.keystone;

  enableSwap = cfg.swapSize != "";
  importDir = builtins.dirOf cfg.device;

  tpmCrypttabOpts = lib.optionals keystoneCfg.tpm.enable [
    "tpm2-measure-pcr=yes"
    "tpm2-device=auto"
  ];
in
{
  config = mkMerge [
    # --- ZFS layout ---------------------------------------------------------
    (mkIf (cfg.type == "zfs") {
      boot.supportedFilesystems = [ "zfs" ];

      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;

      boot.initrd = {
        systemd.enable = true;
        systemd.emergencyAccess = mkDefault true;

        # NixOS's generic import service races the credstore orchestration.
        systemd.services.zfs-import-rpool.enable = false;

        # Import the pool without mounting so the credstore zvol exists
        # before systemd-cryptsetup needs it.
        systemd.services.import-rpool-bare = {
          after = [ "modprobe@zfs.service" ] ++ [ (utils.escapeSystemdPath cfg.device + ".device") ];
          requires = [ "modprobe@zfs.service" ];
          wants = [ "cryptsetup-pre.target" ] ++ [ (utils.escapeSystemdPath cfg.device + ".device") ];
          before = [ "cryptsetup-pre.target" ];
          unitConfig.DefaultDependencies = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          path = [ config.boot.zfs.package ];
          script =
            let
              # SECURITY: refuse to mount datasets whose encryptionroot is not
              # rpool/crypt — prevents substituting an unencrypted filesystem.
              shouldCheckFS = fs: fs.fsType == "zfs" && utils.fsNeededForBoot fs;
              checkFS = fs: ''
                encroot="$(zfs get -H -o value encryptionroot ${fs.device})"
                if [ "$encroot" != rpool/crypt ]; then
                  echo ${fs.device} has invalid encryptionroot "$encroot" >&2
                  exit 1
                fi
              '';
            in
            ''
              function cleanup() {
                exit_code=$?
                if [ "$exit_code" != 0 ]; then
                  zpool export rpool
                fi
              }
              trap cleanup EXIT
              zpool import -N -d ${importDir} rpool

              ${lib.concatStringsSep "\n" (
                lib.map checkFS (lib.filter shouldCheckFS config.system.build.fileSystems)
              )}
            '';
        };

        luks.devices.credstore = {
          device = "/dev/zvol/rpool/credstore";
          crypttabExtraOpts = tpmCrypttabOpts;
        };

        supportedFilesystems.ext4 = true;
        systemd.contents."/etc/fstab".text = ''
          /dev/mapper/credstore /etc/credstore ext4 defaults,x-systemd.after=systemd-cryptsetup@credstore.service 0 2
        '';

        # Close the credstore before leaving the initrd.
        systemd.targets.initrd-switch-root = {
          conflicts = [
            "etc-credstore.mount"
            "systemd-cryptsetup@credstore.service"
          ];
          after = [
            "etc-credstore.mount"
            "systemd-cryptsetup@credstore.service"
          ];
        };

        systemd.services.rpool-load-key = {
          requiredBy = [ "initrd.target" ];
          before = [
            "sysroot.mount"
            "initrd.target"
          ];
          requires = [ "import-rpool-bare.service" ];
          after = [ "import-rpool-bare.service" ];
          unitConfig.RequiresMountsFor = "/etc/credstore";
          unitConfig.DefaultDependencies = false;
          serviceConfig = {
            Type = "oneshot";
            ImportCredential = "zfs-sysroot.mount";
            RemainAfterExit = true;
            ExecStart = "${config.boot.zfs.package}/bin/zfs load-key -L file://\"\${CREDENTIALS_DIRECTORY}\"/zfs-sysroot.mount rpool/crypt";
          };
        };

        # udev must settle the zvol before cryptsetup opens it.
        systemd.services.systemd-udevd.before = [ "systemd-cryptsetup@credstore.service" ];
      };

      disko.devices = {
        disk.root = {
          type = "disk";
          device = cfg.device;
          content = {
            type = "gpt";
            partitions = {
              esp = {
                name = "ESP";
                size = cfg.espSize;
                type = "EF00";
                content = {
                  type = "filesystem";
                  format = "vfat";
                  mountpoint = "/boot";
                };
              };
              zfs = {
                end = if enableSwap then "-${cfg.swapSize}" else "-0";
                content = {
                  type = "zfs";
                  pool = "rpool";
                };
              };
              encryptedSwap = mkIf enableSwap {
                size = "100%";
                content = {
                  type = "swap";
                  randomEncryption = true;
                };
              };
            };
          };
        };

        zpool.rpool = {
          type = "zpool";
          rootFsOptions = {
            mountpoint = "none";
            compression = "zstd";
            acltype = "posixacl";
            xattr = "sa";
            atime = "off";
          };
          options.ashift = "12";
          datasets = {
            credstore = {
              type = "zfs_volume";
              size = cfg.credstoreSize;
              content = {
                type = "luks";
                name = "credstore";
                passwordFile = "${./scripts/credstore-password}";
                content = {
                  type = "filesystem";
                  format = "ext4";
                };
              };
            };
            crypt = {
              type = "zfs_fs";
              options.mountpoint = "none";
              options.encryption = "aes-256-gcm";
              options.keyformat = "raw";
              options.keylocation = "file:///etc/credstore/zfs-sysroot.mount";
              preCreateHook = "mount -o X-mount.mkdir /dev/mapper/credstore /etc/credstore && head -c 32 /dev/urandom > /etc/credstore/zfs-sysroot.mount";
              postCreateHook = ''
                umount /etc/credstore && cryptsetup luksClose /dev/mapper/credstore
              '';
            };
            "crypt/system" = {
              type = "zfs_fs";
              mountpoint = "/";
            };
            "crypt/system/nix" = {
              type = "zfs_fs";
              mountpoint = "/nix";
            };
            "crypt/system/var" = {
              type = "zfs_fs";
              mountpoint = "/var";
            };
          };
        };
      };

      # Stage-1 mounts for datasets using zfsutil mount options.
      fileSystems = lib.genAttrs [ "/" "/nix" "/var" ] (fs: {
        device = "rpool/crypt/system${lib.optionalString (fs != "/") fs}";
        fsType = "zfs";
        options = [ "zfsutil" ];
      });

      boot.zfs = {
        forceImportRoot = false;
        allowHibernation = false;
        devNodes = importDir;
      };

      services.zfs.trim.enable = true;
    })

    # --- ext4 layout ---------------------------------------------------------
    (mkIf (cfg.type == "ext4") {
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
      boot.initrd.systemd.enable = true;

      disko.devices.disk.root = {
        type = "disk";
        device = cfg.device;
        content = {
          type = "gpt";
          partitions = {
            esp = {
              name = "ESP";
              size = cfg.espSize;
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
              };
            };
            root = {
              end = if enableSwap then "-${cfg.swapSize}" else "-0";
              content = {
                type = "luks";
                name = "cryptroot";
                passwordFile = "${./scripts/credstore-password}";
                content = {
                  type = "filesystem";
                  format = "ext4";
                  mountpoint = "/";
                };
              };
            };
            swap = mkIf enableSwap {
              size = "100%";
              content =
                if cfg.hibernate then
                  {
                    type = "luks";
                    name = "cryptswap";
                    passwordFile = "${./scripts/credstore-password}";
                    content = {
                      type = "swap";
                    };
                  }
                else
                  {
                    type = "swap";
                    randomEncryption = true;
                  };
            };
          };
        };
      };

      boot.initrd.luks.devices.cryptroot = {
        device = "/dev/disk/by-partlabel/disk-root-root";
        crypttabExtraOpts = tpmCrypttabOpts;
      };

      boot.initrd.luks.devices.cryptswap = mkIf (enableSwap && cfg.hibernate) {
        device = "/dev/disk/by-partlabel/disk-root-swap";
        crypttabExtraOpts = tpmCrypttabOpts;
      };

      boot.resumeDevice = mkIf cfg.hibernate "/dev/mapper/cryptswap";
    })
  ];
}

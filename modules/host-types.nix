# Host-type presets. server/workstation: ZFS; laptop: ext4 to preserve
# hibernation (see docs/mission.md).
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
  config = mkMerge [
    (mkIf (cfg.hostType == "server" || cfg.hostType == "workstation") {
      keystone.storage.type = mkDefault "zfs";
    })
    (mkIf (cfg.hostType == "laptop") {
      keystone.storage.type = mkDefault "ext4";
      keystone.storage.swapSize = mkDefault "2G";
      keystone.storage.hibernate = mkDefault true;
    })
  ];
}

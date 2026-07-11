{
  description = "Keystone fleet configuration";

  inputs.keystone.url = "github:keystone-systems/os";

  outputs =
    { self, keystone, ... }:
    keystone.lib.mkFleet {
      inherit self;
      fleetFile = ./fleet.nix;
      hostsDir = ./hosts;
    };
}

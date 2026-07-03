{
  description = "Keystone fleet configuration";

  inputs.keystone.url = "github:keystone-systems/os";

  outputs =
    { keystone, ... }:
    keystone.lib.mkFleet {
      fleetFile = ./fleet.nix;
      hostsDir = ./hosts;
    };
}

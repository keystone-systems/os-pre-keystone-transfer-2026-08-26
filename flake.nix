{
  description = "Keystone OS — declarative, secure configuration-as-code for homelab fleets";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.05";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v0.4.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      disko,
      lanzaboote,
    }:
    let
      system = "x86_64-linux";

      # Dev fleet: the starter template dogfooded with the harness overlay.
      devFleet = self.lib.mkFleet {
        inherit self;
        fleetFile = ./templates/default/fleet.nix;
        hostsDir = ./templates/default/hosts;
        extraModules = [ ./harness/vm-profile.nix ];
        installerModules = [ ./harness/vm-profile.nix ];
      };

      # Pure fleet: the template with no harness overlay — source of the
      # published standard ISO (REQ-001.3.3).
      pureFleet = self.lib.mkFleet {
        inherit self;
        fleetFile = ./templates/default/fleet.nix;
        hostsDir = ./templates/default/hosts;
      };
    in
    {
      nixosModules.default = {
        imports = [
          disko.nixosModules.disko
          lanzaboote.nixosModules.lanzaboote
          ./modules
        ];
      };

      lib.mkFleet = import ./lib/mk-fleet.nix {
        inherit nixpkgs;
        keystone = self;
      };

      # REQ-001.2: starter template for a user-owned fleet repository.
      templates.default = {
        path = ./templates/default;
        description = "Keystone fleet starter: fleet.nix + server/workstation/laptop hosts";
      };

      nixosConfigurations = devFleet.nixosConfigurations;

      packages.${system} = devFleet.packages.${system} // {
        standard-iso = pureFleet.packages.${system}.installer-iso;
      };
    };
}

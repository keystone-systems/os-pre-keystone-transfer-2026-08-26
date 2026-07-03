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

      checks.${system} =
        let
          pkgs = nixpkgs.legacyPackages.${system};
          hostNames = [
            "server"
            "workstation"
            "laptop"
          ];
          # REQ-001.2 verification: starter host names match their declared
          # host types.
          typesMatch = nixpkgs.lib.all (
            name: devFleet.nixosConfigurations.${name}.config.keystone.hostType == name
          ) hostNames;
        in
        {
          template-layout = pkgs.runCommand "template-layout-check" { } ''
            t=${./templates/default}
            for p in fleet.nix hosts/server hosts/workstation hosts/laptop README.md; do
              [ -e "$t/$p" ] || { echo "starter template missing $p" >&2; exit 1; }
            done
            grep -qi "renam" "$t/README.md" || {
              echo "template README lacks host rename guidance" >&2; exit 1;
            }
            touch $out
          '';
          host-types =
            assert typesMatch;
            pkgs.runCommand "host-types-check" { } "touch $out";
          harness-lint = pkgs.runCommand "harness-lint" { } ''
            ${pkgs.ruff}/bin/ruff check --no-cache ${./harness/src}
            touch $out
          '';
        };
    };
}

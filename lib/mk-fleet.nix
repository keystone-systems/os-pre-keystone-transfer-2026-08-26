# mkFleet: turn a fleet.nix + hosts/ directory into flake outputs.
# One level of indirection only — hosts are plain NixOS modules.
{ nixpkgs, keystone }:
{
  # Path to the shared global fleet configuration file (an attrset).
  fleetFile,
  # Directory whose subdirectories are host declarations; the directory name
  # is the hostname.
  hostsDir,
  # The fleet flake's own source (`self`); embedded into custom ISOs at
  # /etc/keystone/fleet so `ks install` can build hosts from it.
  self ? null,
  # Extra NixOS modules applied to every host (used by the VM harness).
  extraModules ? [ ],
  # Extra modules applied to the installer ISO.
  installerModules ? [ ],
  system ? "x86_64-linux",
}:
let
  lib = nixpkgs.lib;
  fleet = import fleetFile;

  hostNames = builtins.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir hostsDir)
  );

  mkHost =
    name:
    nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        keystone.nixosModules.default
        (hostsDir + "/${name}")
        {
          networking.hostName = name;
          keystone.fleet = fleet;
        }
      ]
      ++ extraModules;
    };

  nixosConfigurations = lib.genAttrs hostNames mkHost;

  mkIso =
    extra:
    (nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        ./installer-iso.nix
        {
          _module.args.fleet = fleet;
          # Custom ISOs embed the user's fleet repository for `ks install`.
          _module.args.fleetSource = self;
        }
      ]
      ++ installerModules
      ++ extra;
    }).config.system.build.isoImage;

  # Offline manifest: per-host prebuilt store paths. Referencing them from
  # /etc pulls their closures into the ISO, so `ks install` needs no network
  # and no evaluation.
  offlineManifest = {
    environment.etc = lib.mkMerge (
      map (name: {
        "keystone/hosts/${name}/toplevel".text =
          "${nixosConfigurations.${name}.config.system.build.toplevel}";
        "keystone/hosts/${name}/disko-format".text =
          "${nixosConfigurations.${name}.config.system.build.diskoScript}";
      }) hostNames
    );
  };
in
{
  inherit nixosConfigurations;

  packages.${system} = {
    # REQ-001.3.1: ISO configured from the user repository's fleet settings.
    installer-iso = mkIso [ ];
    # REQ-001.3.2: offline ISO embedding every host closure and install
    # script so the install flow needs no network access.
    installer-iso-offline = mkIso [ offlineManifest ];
  };
}

{
  description = "Keystone OS fleet harness — run every fleet host as a local QEMU VM (REQ-001 verification path)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.05";
  };

  outputs =
    { self, nixpkgs }:
    let
      lib = nixpkgs.lib;
    in
    {
      # Consumed by a user's ks-config flake:
      #   apps.x86_64-linux = keystone-os.lib.mkFleetHarness {
      #     nixosConfigurations = self.nixosConfigurations;
      #   };
      # yielding `nix run .#vm-<host>` per host and `nix run .#fleet` to boot
      # them all headless with SSH forwarded from basePort + index.
      #
      # `vm-<host>` and `fleet` are the PRIMARY tier: fresh-install
      # semantics, self-contained — what boots here is what a real install
      # produces. `devModules.<host>` (a list of modules merged into that
      # host's vmVariant) yields an additional `vm-dev-<host>` app carrying
      # deliberate impurities (live 9p config mounts, auto-login) for fast
      # iteration; dev variants never feed the fleet app.
      lib.mkFleetHarness =
        {
          nixosConfigurations,
          system ? "x86_64-linux",
          basePort ? 2200,
          # Each VM's graphical console is served by QEMU's built-in VNC
          # server on display :(vncDisplayBase + index), i.e. TCP port
          # 5900 + vncDisplayBase + index, bound on all interfaces so a
          # remote machine can attach. VNC here is unauthenticated — reach
          # it over a trusted network (tailnet) or an SSH tunnel.
          vncDisplayBase ? 0,
          devModules ? { },
        }:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          # attrNames is sorted, so port assignment is stable across runs.
          indexed = lib.imap0 (i: name: { inherit i name; }) (builtins.attrNames nixosConfigurations);

          vncDisplay = i: vncDisplayBase + i;
          vncPort = i: 5900 + vncDisplay i;

          # Headed vmVariant: the console goes to VNC instead of a local
          # window, so the fleet runs fine on a headless workstation while
          # remote clients attach to each host's display. Dev variants share
          # the host's port slot — run the primary or the dev VM, not both.
          vmFor =
            i: name: extraVmModules:
            (nixosConfigurations.${name}.extendModules {
              modules = [
                {
                  virtualisation.vmVariant = {
                    imports = extraVmModules;
                    virtualisation = {
                      memorySize = 4096;
                      cores = 2;
                      graphics = true;
                      qemu.options = [ "-vnc :${toString (vncDisplay i)}" ];
                      forwardPorts = [
                        {
                          from = "host";
                          host.port = basePort + i;
                          guest.port = 22;
                        }
                      ];
                    };
                  };
                }
              ];
            }).config.system.build.vm;

          mkVmApp = i: name: extraVmModules: suffix: {
            type = "app";
            program = toString (
              pkgs.writeShellScript "run-${name}${suffix}-vm" ''
                echo "${name}${suffix}: ssh -p ${toString (basePort + i)} localhost | vnc display :${toString (vncDisplay i)} (port ${toString (vncPort i)})"
                exec ${vmFor i name extraVmModules}/bin/run-${name}-vm "$@"
              ''
            );
          };

          vmApps = lib.listToAttrs (
            map (
              { i, name }:
              {
                name = "vm-${name}";
                value = mkVmApp i name [ ] "";
              }
            ) indexed
          );

          devVmApps = lib.listToAttrs (
            map (
              { i, name }:
              {
                name = "vm-dev-${name}";
                value = mkVmApp i name devModules.${name} "-dev";
              }
            ) (builtins.filter ({ name, ... }: devModules ? ${name}) indexed)
          );

          fleetScript = pkgs.writeShellScript "run-fleet" ''
            set -euo pipefail
            dir="''${KEYSTONE_FLEET_DIR:-$PWD/.fleet}"
            mkdir -p "$dir"
            cd "$dir"
            pids=()
            ${lib.concatMapStrings (
              { i, name }:
              ''
                echo "starting ${name} (ssh -p ${toString (basePort + i)} localhost | vnc port ${toString (vncPort i)})"
                ${vmFor i name [ ]}/bin/run-${name}-vm >"${name}.log" 2>&1 &
                pids+=($!)
              ''
            ) indexed}
            echo "fleet of ${toString (builtins.length indexed)} VM(s) running; disks and logs in $dir"
            echo "Ctrl-C stops the fleet"
            trap 'kill ''${pids[@]} 2>/dev/null || true' INT TERM
            wait
          '';
        in
        vmApps
        // devVmApps
        // {
          fleet = {
            type = "app";
            program = toString fleetScript;
          };
        };
    };
}

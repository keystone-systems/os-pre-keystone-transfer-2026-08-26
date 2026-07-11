# Headscale coordination server — enabled on the fleet member named by
# keystone.fleet.headscale.host.
{
  lib,
  config,
  ...
}:
with lib;
let
  fleet = config.keystone.fleet;
  isHeadscaleHost = fleet.headscale.host == config.networking.hostName;
in
{
  config = mkIf isHeadscaleHost {
    services.headscale = {
      enable = true;
      address = "0.0.0.0";
      port = 8080;
      settings = {
        server_url = fleet.headscale.url;
        ip_prefixes = [ "100.64.0.0/10" ];
        dns.base_domain = "fleet.internal";
        derp.server = {
          enabled = true;
          region_id = 999;
          stun_listen_addr = "0.0.0.0:3478";
        };
      };
    };

    networking.firewall.allowedTCPPorts = [ 8080 ];
    networking.firewall.allowedUDPPorts = [ 3478 ];

    # headscale CLI for user/preauthkey management.
    environment.systemPackages = [ config.services.headscale.package ];
  };
}

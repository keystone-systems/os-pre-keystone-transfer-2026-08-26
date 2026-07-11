# Tailscale client on every fleet host. Joining the fleet is explicit:
#   tailscale up --login-server <keystone.fleet.headscale.url> --auth-key <key>
{ lib, ... }:
{
  services.tailscale.enable = true;

  networking.firewall.trustedInterfaces = [ "tailscale0" ];
  networking.firewall.checkReversePath = "loose";
  networking.firewall.allowedUDPPorts = [ 41641 ];
}

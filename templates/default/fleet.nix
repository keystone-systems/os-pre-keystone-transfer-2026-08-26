# Global fleet configuration shared by every host and the installer ISO.
{
  timeZone = "UTC";

  # SSH public keys with root access on every fleet host and the installer
  # ISO. Add yours before building an ISO or installing a host.
  sshAuthorizedKeys = [
    # "ssh-ed25519 AAAA... you@example.com"
  ];

  headscale = {
    # Which host runs the Headscale coordination server.
    host = "server";
    # Login server URL tailscale clients use to join the fleet.
    url = "http://192.168.100.1:8080";
  };
}

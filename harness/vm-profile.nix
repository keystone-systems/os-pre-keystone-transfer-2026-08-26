# Harness overlay applied to every dev-fleet host and the harness ISO.
# Grants the committed dev harness key root access and wires the second NIC
# onto the QEMU multicast fleet LAN with static addressing.
#
# SECURITY: the harness keypair is committed to this repo for test VMs only —
# never apply this module to a real host.
{
  lib,
  config,
  modulesPath,
  ...
}:
let
  lanIPs = {
    server = "192.168.100.1";
    workstation = "192.168.100.2";
    laptop = "192.168.100.3";
  };
  name = config.networking.hostName;
  ip = lanIPs.${name} or null;
in
{
  # virtio drivers in the initrd — without them the installed system cannot
  # see its own disk.
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  users.users.root.openssh.authorizedKeys.keys = [
    (builtins.readFile ./keys/harness_ed25519.pub)
  ];

  # eth0 = user-mode NIC (internet + host SSH port-forward, DHCP via SLIRP),
  # eth1 = mcast socket fleet LAN.
  networking.usePredictableInterfaceNames = false;
  networking.useDHCP = true;

  networking.interfaces.eth1 = lib.mkIf (ip != null) {
    ipv4.addresses = [
      {
        address = ip;
        prefixLength = 24;
      }
    ];
  };

  networking.extraHosts = lib.concatStrings (
    lib.mapAttrsToList (host: addr: "${addr} ${host}\n") lanIPs
  );

  services.qemuGuest.enable = true;
}

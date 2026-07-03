# Keystone installer ISO: minimal NixOS installation media that fleet SSH
# keys can reach over the network, so installs can be driven remotely
# (nixos-anywhere) or locally (ks install).
{
  lib,
  pkgs,
  fleet,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
  ];

  users.users.root.openssh.authorizedKeys.keys = fleet.sshAuthorizedKeys;

  # Secure Boot keys are generated in the install environment and seeded into
  # the target before lanzaboote signs the boot chain.
  environment.systemPackages = [ pkgs.sbctl ];

  services.openssh.enable = true;
  services.openssh.settings.PermitRootLogin = lib.mkForce "prohibit-password";

  # disko needs ZFS userland when formatting zfs host layouts.
  boot.supportedFilesystems = [ "zfs" ];

  # Keep the install console reachable over serial (VMs, headless servers).
  boot.kernelParams = [
    "console=tty0"
    "console=ttyS0,115200"
  ];

  networking.hostName = "keystone-installer";
  system.stateVersion = lib.mkDefault "25.05";
}

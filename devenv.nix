{ pkgs, ... }:

{
  # Tools for the VM harness (harness/) and Nix development.
  packages = with pkgs; [
    qemu
    swtpm
    sshpass
    uv
    ruff
    nixos-anywhere
    yq-go
  ];

  languages.python = {
    enable = true;
    uv.enable = true;
  };
}

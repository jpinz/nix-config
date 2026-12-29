# System configuration for my Apple Silicon Mac running Aurora NixOS.
# Mirrors the installer-generated /etc/nixos flake.
{ ... }:
{
  imports = [
    # Installer-generated profile and filesystem identities (keep as generated).
    ./machine.nix
  ];

  networking.hostName = "aurora";

  # Make `sudo aurora-update` update and rebuild from this flake instead of /etc/nixos.
  aurora.update.flake = "/home/julian/nix-config#aurora";
}

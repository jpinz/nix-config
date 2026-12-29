{ pkgs, ... }:
{
  fontProfiles = {
    enable = true;
    monospace = {
      family = "CaskaydiaCove Nerd Font Mono";
      package = pkgs.nerd-fonts.caskaydia-cove;
    };
    regular = {
      family = "Fira Sans";
      package = pkgs.fira;
    };
  };
}

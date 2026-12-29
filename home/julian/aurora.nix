{ pkgs, ... }:
{
  imports = [
    ./global
    ./features/cli/git.nix
  ];

  home = {
    packages = with pkgs; [
      github-copilot-cli
    ];
    stateVersion = "26.05";
  };
}

{ pkgs, ... }:
{
  imports = [
    ./global
  ];

  home = {
    packages = with pkgs; [
      github-copilot-cli
    ];
    stateVersion = "26.05";
  };
}

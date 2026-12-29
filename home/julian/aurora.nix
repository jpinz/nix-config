{ pkgs, ... }:
{
  imports = [
    ./global
    ./features/cli
    ./features/desktop/common/vscode.nix
    ./features/desktop/common/font.nix
    ./features/desktop/common/kitty.nix
  ];

  # Luciole (installed system-wide with the Noctalia stack) opens folders.
  xdg.mimeApps = {
    enable = true;
    defaultApplications."inode/directory" = "dev.noctalia.luciole.desktop";
  };

  home.pointerCursor = {
    enable = true;
    package = pkgs.adwaita-icon-theme;
    name = "Adwaita";
    size = 24;
    gtk.enable = true;
  };

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  # Noctalia (installed system-wide) base config; Settings UI changes are layered on top.
  programs.noctalia = {
    enable = true;
    package = null;
    # Lock after 10 minutes idle.
    settings.idle.behavior.lock.enabled = true;
    # Like GNOME's Aurora top bar: on the notched built-in panel, a full-width bar exactly
    # as tall as the notch rows (74 px = 37 logical at scale 2), with an empty center lane
    # under the camera and padding to clear the rounded screen corners.
    settings.bar.default.monitor."eDP-1" = {
      thickness = 37;
      margin_ends = 0;
      radius_top_left = 0;
      radius_top_right = 0;
      padding = 24;
      start = [
        "launcher"
        "workspaces"
        "clock"
      ];
      center = [ ];
    };
  };

  # Lock before suspend (lid close) and on `loginctl lock-session`; swayidle holds the
  # logind sleep inhibitor until the lock command returns.
  services.swayidle = {
    enable = true;
    events = {
      before-sleep = "noctalia msg session lock";
      lock = "noctalia msg session lock";
    };
  };

  home = {
    packages = with pkgs; [
      github-copilot-cli
    ];
    stateVersion = "26.05";
  };
}

# System configuration for my Apple Silicon Mac running Aurora NixOS.
# Mirrors the installer-generated /etc/nixos flake.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    # Installer-generated profile and filesystem identities (keep as generated).
    ./machine.nix
    # Generated with `nixos-generate-config --no-filesystems`; machine.nix owns the mounts.
    ./hardware-configuration.nix

    # Fish as login shell (wheel/networkmanager/video groups, SSH key) like the other hosts.
    ../common/global/fish.nix
    ../common/users/julian.nix
    # Port 2222, keys only, no root login.
    ../common/global/openssh.nix
  ];

  networking.hostName = "aurora";

  # Make `sudo aurora-update` update and rebuild from this flake instead of /etc/nixos.
  aurora.update.flake = "/home/julian/nix-config#aurora";

  # Run sshd at boot like the other hosts (Aurora otherwise only starts it on demand).
  aurora.openssh.startAtBoot = true;
  # With PasswordAuthentication off, PAM keyboard-interactive would still accept passwords.
  services.openssh.settings.KbdInteractiveAuthentication = false;
  # gnome-keyring's gcr-ssh-agent is the SSH agent; only one agent may be enabled.
  programs.ssh.startAgent = lib.mkForce false;

  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "1password"
      "1password-cli"
    ];

  environment.systemPackages = [ pkgs.xwayland ];

  # Users stay mutable, so the existing password is kept.
  users.users.julian.description = "Julian Pinzer";

  programs = {
    _1password.enable = true;
    _1password-gui = {
      enable = true;
      polkitPolicyOwners = [ "julian" ];
    };

    # Noctalia stack: Umbriel compositor + Noctalia shell, started by the greeter below.
    umbriel.enable = true;
    noctalia = {
      enable = true;
      # NetworkManager, Bluetooth, UPower and power-profiles-daemon. PPD also drives
      # Aurora's power-budget/Low Power Mode services and was previously pulled in by GNOME.
      recommendedServices.enable = true;
    };
  };

  # Keep aurora.desktop = "gnome" (machine.nix) for Aurora's desktop defaults (boot splash,
  # zram, camera denoise, printing, ...), but drop GNOME and GDM in favor of the Noctalia stack.
  services.desktopManager.gnome.enable = false;
  services.displayManager.gdm.enable = false;
  aurora.gnomeInitialSetup.enable = false;

  services.displayManager.noctalia-greeter = {
    enable = true;
    settings.keyboard.layout = "us";
    cursorTheme = {
      package = pkgs.adwaita-icon-theme;
      name = "Adwaita";
    };
  };

  # Luciole provides the file chooser portal (preferred by Umbriel's portal config).
  xdg.portal.extraPortals = [
    pkgs.luciole
    pkgs.xdg-desktop-portal-gtk
  ];

  # System-wide Umbriel config (a ~/.config/umbriel/config.toml would take precedence).
  # It layers overrides on the packaged default config of the installed Umbriel version.
  environment.etc."xdg/umbriel/config.toml".source = (pkgs.formats.toml { }).generate "umbriel.toml" {
    include.files = [ "${config.programs.umbriel.package}/share/umbriel/config.toml" ];

    general.autostart = [ "noctalia" ];

    # Built-in Liquid Retina panel (3456x2234).
    output."eDP-1".scale = 2.0;

    input = {
      touchpad = {
        tap = true;
        natural_scroll = true;
        click_method = "clickfinger";
        disable_while_typing = true;
        accel_profile = "flat";
        sensitivity = 0.3;
      };
      mouse.accel_profile = "flat";
    };

    # Noctalia's recommended Umbriel appearance and rules.
    appearance = {
      prefer_no_csd = true;
      border_width = 2;
      corner_radius = 10;
      blur = {
        enabled = true;
        optimized = true;
        passes = 2;
        radius = 3;
        noise = 2.0e-2;
        brightness = 0.9;
        contrast = 0.9;
        saturation = 1.1;
      };
    };
    window_rule = [
      {
        blur = true;
        blur_optimized = true;
      }
      {
        match.app_id = "^dev.noctalia.Noctalia$";
        default_floating = true;
        default_floating_size_px = {
          width = 1020;
          height = 900;
        };
      }
    ];
    layer_rule = [
      {
        match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd)$";
        blur = true;
        blur_ignore_alpha = 0.6;
        blur_optimized = false;
      }
    ];

    # Mod is Super, on the physical Ctrl key via keyd. Cmd+Space sends Mod+Space and
    # Cmd+Q sends Alt+F4.
    keybinds = {
      "Mod+Space" = "spawn noctalia msg panel-toggle launcher";
      "Mod+S" = "spawn noctalia msg panel-toggle control-center";
      "Mod+E" = {
        action = "spawn luciole";
        repeat = false;
      };
      "Mod+Ctrl+L" = {
        action = "spawn noctalia msg session lock";
        repeat = false;
      };
      "Alt+F4" = {
        action = "window-close";
        repeat = false;
      };
    };
  };

  # Desktop services GNOME used to provide.
  services.gnome.gnome-keyring.enable = true;
  services.gvfs.enable = true;
  services.udisks2.enable = true;

  # macOS-style keys: held Cmd acts as Ctrl (copy/paste/etc.) with a few Mac shortcuts,
  # and physical Ctrl becomes Super, the compositor modifier.
  services.keyd = {
    enable = true;
    keyboards.default = {
      ids = [ "*" ];
      settings = {
        main = {
          leftmeta = "layer(meta_mac)";
          rightmeta = "layer(meta_mac)";
          leftcontrol = "layer(meta)";
        };
        "meta_mac:C" = {
          # Hold Alt while Cmd is held so repeated Tab presses cycle the window switcher.
          tab = "swapm(app_switch_state, A-tab)";
          grave = "swapm(app_switch_state, A-grave)";
          space = "M-space";
          q = "A-f4";
          left = "home";
          right = "end";
          up = "C-home";
          down = "C-end";
          backspace = "macro(S-home backspace)";
        };
        "app_switch_state:A" = { };
      };
    };
  };
}

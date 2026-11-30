{ config, ... }:
let
  cfg = config.services.calibre-web;
  library = "/mnt/data/ebooks/calibre-web";
in
{
  services.calibre-web = {
    enable = true;
    group = "services";
    listen.ip = "0.0.0.0";
    listen.port = 8083;
    openFirewall = true;
    options = {
      calibreLibrary = library;
      enableBookUploading = true;
      enableBookConversion = true;
    };
  };

  systemd.tmpfiles.rules = [
    "d ${library} 2770 ${cfg.user} ${cfg.group} -"
  ];

  systemd.services = {
    calibre-library-init = {
      description = "Initialize the Calibre library";
      after = [ "systemd-tmpfiles-setup.service" ];
      unitConfig.RequiresMountsFor = [ library ];
      environment.CALIBRE_CONFIG_DIRECTORY = "/run/calibre-library-init";
      serviceConfig = {
        Type = "oneshot";
        User = cfg.user;
        Group = cfg.group;
        UMask = "0007";
        RuntimeDirectory = "calibre-library-init";
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        ReadWritePaths = [ library ];
      };
      script = ''
        if [ ! -f ${library}/metadata.db ]; then
          ${cfg.calibrePackage}/bin/calibredb list --with-library ${library} >/dev/null
        fi
      '';
    };

    calibre-web = {
      requires = [ "calibre-library-init.service" ];
      after = [ "calibre-library-init.service" ];
      unitConfig.RequiresMountsFor = [ library ];
    };
  };
}

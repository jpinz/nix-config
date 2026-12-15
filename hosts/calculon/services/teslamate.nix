{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  dashboards = "${inputs.teslamate}/grafana/dashboards";
in
{
  imports = [ inputs.teslamate.nixosModules.default ];

  services.teslamate = {
    enable = true;
    secretsFile = config.sops.secrets.teslamate_env.path;
    listenAddress = "127.0.0.1";
    port = 4000;
    postgres = {
      enable_server = true;
      database = "teslamate";
      user = "teslamate";
    };
  };

  services.postgresql = {
    settings.listen_addresses = lib.mkForce "";
    ensureUsers = [ { name = "teslamate_grafana"; } ];
    authentication = ''
      local teslamate teslamate_grafana peer map=teslamate_grafana
    '';
    identMap = ''
      teslamate_grafana grafana teslamate_grafana
    '';
  };

  systemd.services.teslamate.requires = [ "postgresql-setup.service" ];
  systemd.services.postgresql-setup.postStart = lib.mkAfter ''
    psql --set=ON_ERROR_STOP=1 --dbname=teslamate <<'SQL'
      GRANT USAGE ON SCHEMA public TO teslamate_grafana;
      GRANT SELECT ON ALL TABLES IN SCHEMA public TO teslamate_grafana;
      ALTER DEFAULT PRIVILEGES FOR ROLE teslamate IN SCHEMA public
        GRANT SELECT ON TABLES TO teslamate_grafana;
    SQL
  '';

  services.grafana = {
    declarativePlugins = lib.mkIf (lib.versionAtLeast config.services.grafana.package.version "13.2") [
      inputs.teslamate.packages.${pkgs.stdenv.hostPlatform.system}.grafana-postgresql-datasource
    ];
    provision.datasources.settings.datasources = [
      {
        name = "TeslaMate";
        uid = "TeslaMate";
        type = "postgres";
        url = "/run/postgresql";
        user = "teslamate_grafana";
        isDefault = false;
        jsonData = {
          database = "teslamate";
          sslmode = "disable";
          postgresVersion = 1700;
        };
      }
    ];
    provision.dashboards.settings.providers = [
      {
        name = "teslamate";
        folder = "TeslaMate";
        folderUid = "Nr4ofiDZk";
        options.path = lib.sources.sourceByRegex dashboards [ "^[^/]*\\.json$" ];
      }
      {
        name = "teslamate_internal";
        folder = "TeslaMate Internal";
        folderUid = "Nr5ofiDZk";
        options.path = lib.sources.sourceFilesBySuffices "${dashboards}/internal" [ ".json" ];
      }
      {
        name = "teslamate_reports";
        folder = "TeslaMate Reports";
        folderUid = "Nr6ofiDZk";
        options.path = lib.sources.sourceFilesBySuffices "${dashboards}/reports" [ ".json" ];
      }
    ];
  };
}

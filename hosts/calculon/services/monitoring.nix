{ config, pkgs, ... }:
let
  textfileDirectory = "/var/lib/prometheus-node-textfile";
  exporters = {
    node = 9100;
    nvidia-gpu = 9835;
    systemd = 9558;
    smartctl = 9633;
    zfs = 9134;
  };
  panel = id: title: x: y: unit: targets: {
    inherit id title targets;
    type = "timeseries";
    datasource = {
      type = "prometheus";
      uid = "prometheus";
    };
    gridPos = {
      inherit x y;
      w = 12;
      h = 8;
    };
    fieldConfig.defaults.unit = unit;
  };
  dashboard = pkgs.writeText "calculon-overview.json" (
    builtins.toJSON {
      uid = "calculon-overview";
      title = "Calculon Overview";
      schemaVersion = 39;
      refresh = "30s";
      time = {
        from = "now-6h";
        to = "now";
      };
      panels = [
        (panel 1 "Power" 0 0 "watt" [
          {
            expr = "rate(calculon_cpu_package_energy_joules_total[2m])";
            legendFormat = "CPU package";
            refId = "A";
          }
          {
            expr = "nvidia_smi_power_draw_watts";
            legendFormat = "GPU";
            refId = "B";
          }
        ])
        (panel 2 "CPU and GPU utilization" 12 0 "percentunit" [
          {
            expr = "1 - avg(rate(node_cpu_seconds_total{mode=\"idle\"}[2m]))";
            legendFormat = "CPU";
            refId = "A";
          }
          {
            expr = "nvidia_smi_utilization_gpu_ratio";
            legendFormat = "GPU";
            refId = "B";
          }
        ])
        (panel 3 "Memory" 0 8 "bytes" [
          {
            expr = "node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes";
            legendFormat = "RAM used";
            refId = "A";
          }
          {
            expr = "node_memory_MemTotal_bytes";
            legendFormat = "RAM total";
            refId = "B";
          }
          {
            expr = "nvidia_smi_memory_used_bytes";
            legendFormat = "GPU memory used";
            refId = "C";
          }
        ])
        (panel 4 "Filesystem available" 12 8 "bytes" [
          {
            expr = "node_filesystem_avail_bytes{fstype!~\"tmpfs|devtmpfs|overlay|squashfs\"}";
            legendFormat = "{{mountpoint}}";
            refId = "A";
          }
        ])
        (panel 5 "Network throughput" 0 16 "Bps" [
          {
            expr = "rate(node_network_receive_bytes_total{device!=\"lo\"}[2m])";
            legendFormat = "{{device}} received";
            refId = "A";
          }
          {
            expr = "rate(node_network_transmit_bytes_total{device!=\"lo\"}[2m])";
            legendFormat = "{{device}} sent";
            refId = "B";
          }
        ])
        (panel 6 "Collector health" 12 16 "short" [
          {
            expr = "up";
            legendFormat = "{{job}}";
            refId = "A";
          }
        ])
        (panel 7 "Service CPU usage" 0 24 "percentunit" [
          {
            expr = "topk(10, sum by (id) (rate(container_cpu_usage_seconds_total{id=~\"/system.slice/.*[.]service\"}[2m])))";
            legendFormat = "{{id}}";
            refId = "A";
          }
        ])
        (panel 8 "Service memory usage" 12 24 "bytes" [
          {
            expr = "topk(10, container_memory_working_set_bytes{id=~\"/system.slice/.*[.]service\"})";
            legendFormat = "{{id}}";
            refId = "A";
          }
        ])
      ];
    }
  );
  dashboardDirectory = pkgs.linkFarm "grafana-calculon-dashboards" (
    [
      {
        name = "overview.json";
        path = dashboard;
      }
    ]
    ++ import ./monitoring-dashboards.nix { inherit pkgs panel; }
  );
in
{
  services.prometheus = {
    enable = true;
    listenAddress = "127.0.0.1";
    retentionTime = "30d";
    globalConfig.scrape_interval = "15s";
    exporters.node = {
      enable = true;
      listenAddress = "127.0.0.1";
      enabledCollectors = [ "textfile" ];
      extraFlags = [ "--collector.textfile.directory=${textfileDirectory}" ];
    };
    exporters.nvidia-gpu = {
      enable = true;
      listenAddress = "127.0.0.1";
    };
    exporters.systemd = {
      enable = true;
      listenAddress = "127.0.0.1";
    };
    exporters.smartctl = {
      enable = true;
      listenAddress = "127.0.0.1";
      maxInterval = "5m";
    };
    exporters.zfs = {
      enable = true;
      listenAddress = "127.0.0.1";
    };
    scrapeConfigs =
      (builtins.attrValues (
        builtins.mapAttrs (name: port: {
          job_name = name;
          static_configs = [ { targets = [ "127.0.0.1:${toString port}" ]; } ];
        }) exporters
      ))
      ++ [
        {
          job_name = "prometheus";
          static_configs = [ { targets = [ "127.0.0.1:9090" ]; } ];
        }
        {
          job_name = "caddy";
          static_configs = [ { targets = [ "127.0.0.1:2019" ]; } ];
        }
        {
          job_name = "cadvisor";
          static_configs = [ { targets = [ "127.0.0.1:9280" ]; } ];
        }
      ];
  };

  services.cadvisor = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = 9280;
  };

  systemd.tmpfiles.rules = [ "d ${textfileDirectory} 0755 root root -" ];
  systemd.services.cpu-package-energy = {
    description = "Collect CPU package energy for Prometheus";
    serviceConfig.Type = "oneshot";
    script = ''
      ${pkgs.coreutils}/bin/rm -f ${textfileDirectory}/cpu-energy.prom
      read -r energy < /sys/class/powercap/intel-rapl:0/energy_uj
      temporary=$(${pkgs.coreutils}/bin/mktemp ${textfileDirectory}/cpu-energy.XXXXXX)
      trap '${pkgs.coreutils}/bin/rm -f "$temporary"' EXIT
      printf '# HELP calculon_cpu_package_energy_joules_total CPU package energy in joules.\n# TYPE calculon_cpu_package_energy_joules_total counter\ncalculon_cpu_package_energy_joules_total %s.%06d\n' \
        "$((energy / 1000000))" "$((energy % 1000000))" > "$temporary"
      ${pkgs.coreutils}/bin/chmod 0644 "$temporary"
      ${pkgs.coreutils}/bin/mv "$temporary" ${textfileDirectory}/cpu-energy.prom
    '';
  };
  systemd.timers.cpu-package-energy = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "15s";
      OnUnitActiveSec = "15s";
    };
  };

  systemd.services.calculon-power-mqtt = {
    description = "Publish Calculon power readings to Home Assistant";
    wantedBy = [ "multi-user.target" ];
    wants = [
      "network-online.target"
      "prometheus.service"
    ];
    after = [
      "network-online.target"
      "prometheus.service"
    ];
    serviceConfig = {
      DynamicUser = true;
      LoadCredential = "mqtt-password:${config.sops.secrets.calculon_mqtt_password.path}";
      ExecStart = "${
        pkgs.python3.withPackages (python: [ python.paho-mqtt ])
      }/bin/python3 ${./power-mqtt.py}";
      Restart = "always";
      RestartSec = 10;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
    };
  };

  services.loki = {
    enable = true;
    configuration = {
      auth_enabled = false;
      server = {
        http_listen_address = "127.0.0.1";
        http_listen_port = 3100;
        grpc_listen_address = "127.0.0.1";
      };
      common = {
        path_prefix = "/var/lib/loki";
        instance_addr = "127.0.0.1";
        instance_interface_names = [ "lo" ];
        replication_factor = 1;
        ring.kvstore.store = "inmemory";
        storage.filesystem = {
          chunks_directory = "/var/lib/loki/chunks";
          rules_directory = "/var/lib/loki/rules";
        };
      };
      schema_config.configs = [
        {
          from = "2024-01-01";
          store = "tsdb";
          object_store = "filesystem";
          schema = "v13";
          index = {
            prefix = "index_";
            period = "24h";
          };
        }
      ];
      limits_config.retention_period = "168h";
      compactor = {
        working_directory = "/var/lib/loki/compactor";
        retention_enabled = true;
        delete_request_store = "filesystem";
      };
    };
  };

  services.alloy = {
    enable = true;
    extraFlags = [ "--server.http.listen-addr=127.0.0.1:12345" ];
  };
  environment.etc."alloy/journal.alloy".text = ''
    loki.source.journal "system" {
      forward_to = [loki.relabel.journal.receiver]
      labels = { job = "systemd-journal", host = "calculon" }
    }

    loki.relabel "journal" {
      forward_to = [loki.write.local.receiver]
      rule {
        source_labels = ["__journal__systemd_unit"]
        target_label = "unit"
      }
    }

    loki.write "local" {
      endpoint {
        url = "http://127.0.0.1:3100/loki/api/v1/push"
      }
    }
  '';

  systemd.services.grafana.preStart = ''
    umask 077
    for name in admin-password secret-key; do
      if [ ! -s /var/lib/grafana/$name ]; then
        ${pkgs.openssl}/bin/openssl rand -base64 32 > /var/lib/grafana/$name
      fi
    done
  '';
  services.grafana = {
    enable = true;
    settings.security = {
      admin_password = "$__file{/var/lib/grafana/admin-password}";
      secret_key = "$__file{/var/lib/grafana/secret-key}";
    };
    settings.server = {
      http_addr = "127.0.0.1";
      http_port = 3000;
      domain = "calculon.home";
      root_url = "http://calculon.home/grafana/";
      serve_from_sub_path = true;
    };
    provision = {
      enable = true;
      datasources.settings.datasources = [
        {
          name = "Prometheus";
          uid = "prometheus";
          type = "prometheus";
          url = "http://127.0.0.1:9090";
          isDefault = true;
        }
        {
          name = "Loki";
          type = "loki";
          url = "http://127.0.0.1:3100";
        }
      ];
      dashboards.settings.providers = [
        {
          name = "Calculon";
          options.path = dashboardDirectory;
        }
      ];
    };
  };
}

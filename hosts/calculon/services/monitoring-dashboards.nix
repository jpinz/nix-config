{ pkgs, panel }:
let
  target = expr: legendFormat: {
    inherit expr legendFormat;
    refId = "A";
  };
  base = uid: title: panels: {
    inherit uid title panels;
    schemaVersion = 39;
    refresh = "30s";
    time = {
      from = "now-6h";
      to = "now";
    };
  };
  hardware = base "calculon-hardware" "Calculon Hardware" [
    (panel 1 "Power" 0 0 "watt" [
      (target "rate(calculon_cpu_package_energy_joules_total[2m])" "CPU package")
      {
        expr = "nvidia_smi_power_draw_watts";
        legendFormat = "GPU";
        refId = "B";
      }
    ])
    (panel 2 "CPU and GPU utilization" 12 0 "percentunit" [
      (target "1 - avg(rate(node_cpu_seconds_total{mode=\"idle\"}[2m]))" "CPU")
      {
        expr = "nvidia_smi_utilization_gpu_ratio";
        legendFormat = "GPU";
        refId = "B";
      }
    ])
    (panel 3 "Temperatures" 0 8 "celsius" [
      (target "node_hwmon_temp_celsius" "{{chip}} {{sensor}}")
      {
        expr = "nvidia_smi_temperature_gpu";
        legendFormat = "GPU";
        refId = "B";
      }
      {
        expr = "smartctl_device_temperature";
        legendFormat = "{{device}}";
        refId = "C";
      }
    ])
    (panel 4 "Memory" 12 8 "bytes" [
      (target "node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes" "RAM used")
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
    (panel 5 "Filesystem available" 0 16 "bytes" [
      (target "node_filesystem_avail_bytes{fstype!~\"tmpfs|devtmpfs|overlay|squashfs\"}" "{{mountpoint}}")
    ])
    (panel 6 "Disk throughput" 12 16 "Bps" [
      (target "rate(node_disk_read_bytes_total[2m])" "{{device}} read")
      {
        expr = "rate(node_disk_written_bytes_total[2m])";
        legendFormat = "{{device}} written";
        refId = "B";
      }
    ])
    (panel 7 "Disk SMART health" 0 24 "short" [
      (target "smartctl_device_smart_status" "{{device}}")
    ])
    (panel 8 "Network throughput" 12 24 "Bps" [
      (target "rate(node_network_receive_bytes_total{device!=\"lo\"}[2m])" "{{device}} received")
      {
        expr = "rate(node_network_transmit_bytes_total{device!=\"lo\"}[2m])";
        legendFormat = "{{device}} sent";
        refId = "B";
      }
    ])
  ];
  services = [
    "alloy"
    "audiobookshelf"
    "bazarr"
    "caddy"
    "cadvisor"
    "cloudflared-audiobookshelf"
    "doplarr"
    "freshrss-updater"
    "glance"
    "grafana"
    "homebox"
    "lidarr"
    "loki"
    "navidrome"
    "phpfpm-freshrss"
    "plex"
    "podman-kometa"
    "podman-notifiarr"
    "podman-profilarr"
    "podman-profilarr-parser"
    "podman-romm"
    "podman-romm-db"
    "podman-tracearr"
    "podman-tunarr"
    "prometheus"
    "prometheus-node-exporter"
    "prometheus-nvidia-gpu-exporter"
    "prometheus-smartctl-exporter"
    "prometheus-systemd-exporter"
    "prometheus-zfs-exporter"
    "prowlarr"
    "radarr"
    "rustdesk-relay"
    "rustdesk-signal"
    "sabnzbd"
    "samba-nmbd"
    "samba-smbd"
    "samba-winbindd"
    "samba-wsdd"
    "sonarr"
    "sonarr-anime"
  ];
  serviceDashboard =
    service:
    let
      unit = "${service}.service";
      id = "/system.slice/(.*/)?${service}[.]service";
      dashboard = base "calculon-${service}" "Calculon - ${service}" [
        (panel 1 "Unit state" 0 0 "short" [
          (target "systemd_unit_state{name=\"${unit}\"}" "{{state}}")
        ])
        (panel 2 "CPU usage" 12 0 "percentunit" [
          (target "sum(rate(container_cpu_usage_seconds_total{id=~\"${id}\"}[2m]))" "CPU cores")
        ])
        (panel 3 "Memory working set" 0 8 "bytes" [
          (target "container_memory_working_set_bytes{id=~\"${id}\"}" "Memory")
        ])
        (panel 4 "Disk I/O" 12 8 "Bps" [
          (target "sum(rate(container_fs_reads_bytes_total{id=~\"${id}\"}[2m]))" "Read")
          {
            expr = "sum(rate(container_fs_writes_bytes_total{id=~\"${id}\"}[2m]))";
            legendFormat = "Written";
            refId = "B";
          }
        ])
        {
          id = 5;
          title = "Journal";
          type = "logs";
          datasource = {
            type = "loki";
            uid = "$logs";
          };
          gridPos = {
            x = 0;
            y = 16;
            w = 24;
            h = 12;
          };
          targets = [
            {
              expr = "{job=\"systemd-journal\", unit=\"${unit}\"}";
              refId = "A";
            }
          ];
        }
      ];
    in
    dashboard
    // {
      templating.list = [
        {
          name = "logs";
          type = "datasource";
          query = "loki";
          hide = 2;
        }
      ];
    };
  file = name: data: {
    name = "${name}.json";
    path = pkgs.writeText "${name}.json" (builtins.toJSON data);
  };
in
[ (file "hardware" hardware) ]
++ map (service: file "service-${service}" (serviceDashboard service)) services

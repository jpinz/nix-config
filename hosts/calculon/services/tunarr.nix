{ ... }:
{
  virtualisation.podman = {
    enable = true;
    autoPrune.enable = true;
  };

  virtualisation.oci-containers = {
    backend = "podman";
    containers.tunarr = {
      # Tunarr, using the latest tag for development purposes.
      image = "docker.io/chrisbenincasa/tunarr:latest";
      autoStart = true;

      environment = {
        TZ = "America/New_York";
        TUNARR_LOG_LEVEL = "info";
      };

      # Glance already uses host port 8000. Plex can reach Tunarr on 8001.
      ports = [ "8001:8000" ];
      volumes = [
        "/var/lib/tunarr:/config/tunarr"
        "/mnt/data:/mnt/data:ro"
        "/mnt/archive:/mnt/archive:ro"
      ];
    };
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/tunarr 0750 root root -"
  ];
}
{ pkgs, ... }:
{
  services.audiobookshelf = {
    enable = true;
    group = "services";
    host = "127.0.0.1";
    package = pkgs.audiobookshelf.override { routerBasePath = "/audiobooks"; };
    port = 8888;
    openFirewall = false;
  };

  systemd.services.audiobookshelf.environment.ROUTER_BASE_PATH = "/audiobooks";
}

{ config, ... }:
{
  services.caddy = {
    enable = true;

    # Shared route configuration
    globalConfig = ''
      servers {
        metrics
      }
    '';

    # Plain HTTP; avoids ACME/Let's Encrypt attempts for `.home` names.
    virtualHosts."http://:80".extraConfig = ''
      encode zstd gzip

      handle /sonarr-anime* {
        reverse_proxy 127.0.0.1:8990
      }

      handle /sonarr* {
        reverse_proxy 127.0.0.1:8989
      }

      handle /radarr* {
        reverse_proxy 127.0.0.1:7878
      }

      handle /prowlarr* {
        reverse_proxy 127.0.0.1:9696
      }

      handle /sabnzbd* {
        reverse_proxy 127.0.0.1:8080
      }

      handle /lidarr* {
        reverse_proxy 127.0.0.1:8686
      }

      handle /music* {
        uri replace /music /lidarr
        reverse_proxy 127.0.0.1:8686
      }

      handle /movies* {
        uri replace /movies /radarr
        reverse_proxy 127.0.0.1:7878
      }

      handle /tv* {
        uri replace /tv /sonarr
        reverse_proxy 127.0.0.1:8989
      }

      handle /ebooks* {
        uri replace /ebooks /calibre
        reverse_proxy 127.0.0.1:8083 {
          header_up X-Script-Name /calibre
        }
      }

      handle /calibre* {
        reverse_proxy 127.0.0.1:8083 {
          header_up X-Script-Name /calibre
        }
      }

      handle /audiobooks* {
        reverse_proxy 127.0.0.1:8888
      }

      handle /audiobookshelf* {
        redir /audiobooks 308
      }

      handle /navidrome* {
        reverse_proxy 127.0.0.1:4533
      }

      handle /shelfmark* {
        reverse_proxy 127.0.0.1:8084
      }

      handle /copyparty* {
        reverse_proxy 127.0.0.1:3923
      }

      handle /kapowarr* {
        reverse_proxy 127.0.0.1:5656
      }

      handle /rss {
        redir /rss/ 308
      }

      handle_path /rss/* {
        root * ${config.services.freshrss.package}/p
        php_fastcgi unix/${config.services.phpfpm.pools.freshrss.socket} {
          env FRESHRSS_DATA_PATH ${config.services.freshrss.dataDir}
        }
        file_server
      }

      redir /dashboard /dashboard/ 308

      handle_path /dashboard/* {
        reverse_proxy 127.0.0.1:8000
      }

      redir /home* /dashboard/ 308

      handle /notifiarr* {
        reverse_proxy 127.0.0.1:5454
      }

      redir /grafana /grafana/ 308

      handle /grafana/* {
        reverse_proxy 127.0.0.1:3000
      }

      respond "ok" 200
    '';

  };

  # Keep the reverse-proxy reachable on LAN + tailnet, but not from the public internet.
  # (iptables rules are inserted at the top of INPUT so they take precedence.)
  networking.firewall.extraCommands = ''
    iptables -I INPUT 1 -p tcp --dport 80 -j DROP
    iptables -I INPUT 1 -p tcp --dport 80 -s 100.64.0.0/10 -j ACCEPT
    iptables -I INPUT 1 -p tcp --dport 80 -s 192.168.0.0/16 -j ACCEPT
    iptables -I INPUT 1 -p tcp --dport 80 -s 10.0.0.0/8 -j ACCEPT
    iptables -I INPUT 1 -p tcp --dport 80 -s 172.16.0.0/12 -j ACCEPT
    iptables -I INPUT 1 -p tcp --dport 80 -s 127.0.0.0/8 -j ACCEPT
    iptables -I INPUT 1 -p tcp --dport 443 -j DROP
    iptables -I INPUT 1 -p tcp --dport 443 -s 100.64.0.0/10 -j ACCEPT
  '';

  networking.firewall.extraStopCommands = ''
    iptables -D INPUT -p tcp --dport 443 -s 100.64.0.0/10 -j ACCEPT 2>/dev/null || true
    iptables -D INPUT -p tcp --dport 443 -j DROP 2>/dev/null || true
    iptables -D INPUT -p tcp --dport 80 -s 127.0.0.0/8 -j ACCEPT 2>/dev/null || true
    iptables -D INPUT -p tcp --dport 80 -s 172.16.0.0/12 -j ACCEPT 2>/dev/null || true
    iptables -D INPUT -p tcp --dport 80 -s 10.0.0.0/8 -j ACCEPT 2>/dev/null || true
    iptables -D INPUT -p tcp --dport 80 -s 192.168.0.0/16 -j ACCEPT 2>/dev/null || true
    iptables -D INPUT -p tcp --dport 80 -s 100.64.0.0/10 -j ACCEPT 2>/dev/null || true
    iptables -D INPUT -p tcp --dport 80 -j DROP 2>/dev/null || true
  '';
}

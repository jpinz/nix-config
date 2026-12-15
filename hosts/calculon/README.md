# Calculon

Calculon is an AMD Ryzen 5 3600 system running NixOS. It is the home media
server, download automation host, file server, and home-services host. An
NVIDIA GeForce GTX 1060 6GB is configured for Plex hardware transcoding using
NVIDIA's proprietary kernel module, which is required for Pascal GPUs.

## Architecture

- Hostname during migration: `nixos`; change it to `calculon` after retiring the
  old host
- Remote administration: SSH on port `2222`, public-key authentication only
- Private remote access: Tailscale
- Public access: selected routes through a Cloudflare Tunnel; ingress rules are
  managed in Cloudflare, not in this repository
- Local reverse proxy: Caddy on port `80`, restricted to private LAN and
  Tailscale address ranges
- Service account model: media services share the `services` group so they can
  move files between the download and library directories

### Storage

The system SSD retains the ext4 installation created by the NixOS installer.
Disko manages only the three data disks and assumes these exact stable device
IDs:

<!-- markdownlint-disable MD013 -->

| Devices | Pool/filesystem | Layout | Mount point | Purpose |
| --- | --- | --- | --- | --- |
| Samsung SSD `S4PGNG0KC19095L` | ext4 | Installer-managed | `/` | Operating system and service state |
| WDC `7SGH1MDC`, `1EHVGXHZ`, `7SGGTZ9C` | `tank` | Three-disk RAID-Z1 | `/mnt/data` | Media library |

<!-- markdownlint-enable MD013 -->

`tank` uses Zstandard compression with access-time updates disabled. The
configuration creates these shared directories with group-writable, setgid
permissions:

```text
/mnt/downloads/{complete,incomplete}
/mnt/data/{tv,anime,movies,music,ebooks}
```

`/mnt/downloads` is on the system SSD; only `/mnt/data` is on `tank`. RAID-Z is
not a backup, and this configuration does not currently configure ZFS snapshots,
replication, or an off-site backup.

## Services

Unless noted otherwise, web services are accessed over private networking at
`http://calculon.home`. Services behind Caddy are bound to loopback and should
be opened using their path rather than their application port.

<!-- markdownlint-disable MD013 -->

| Service | Address | Purpose |
| --- | --- | --- |
| Glance | `/dashboard/` | Home dashboard and service status |
| Sonarr | `/sonarr` | TV library automation |
| Sonarr Anime | `/sonarr-anime` | Anime library automation |
| Radarr | `/radarr` | Movie library automation |
| Lidarr | `/lidarr` | Music library automation |
| Prowlarr | `/prowlarr` | Indexer management for the Arr applications |
| SABnzbd | `/sabnzbd` | Usenet downloader |
| Bazarr | `:6767` | Subtitle management |
| Profilarr | `:6868` | Arr quality profiles and custom formats |
| Doplarr | Discord only | Discord requests routed to Sonarr and Radarr |
| Plex | `:32400/web` | Media streaming and transcoding |
| Tracearr | `:8181` | Plex monitoring, history, and access management |
| RomM | `:8085` | ROM library, metadata, and in-browser emulation |
| Navidrome | `/navidrome` | Music streaming from `/mnt/data/music` |
| Audiobookshelf | `/audiobookshelf` or `:8888` | Audiobook streaming |
| Calibre-Web | `/calibre` or `:8083` | Ebook library browsing, uploads, and conversion |
| Shelfmark | `/shelfmark` or `:8084` | Ebook acquisition into `/mnt/data/ebooks` |
| Samba | `\\calculon\data`, `\\calculon\downloads` | LAN file shares for `julian` |
| Homebox | `:7745` | Home inventory |
| TeslaMate | SSH tunnel (see below) | Tesla driving and charging history |
| Notifiarr | `/notifiarr` | Media-stack monitoring and Discord integration |
| RustDesk Server | RustDesk protocol ports | Private remote-desktop rendezvous and relay |

<!-- markdownlint-enable MD013 -->

## Monitoring

Grafana is available at `http://calculon.home/grafana/` after rebuilding
Calculon. Git flakes exclude untracked files, so add the new monitoring module
to the Git index before rebuilding:

```bash
git add -N hosts/calculon/services/monitoring.nix hosts/calculon/services/monitoring-dashboards.nix hosts/calculon/services/power-mqtt.py
sudo nixos-rebuild switch --flake .#calculon
```

The rebuild also applies any other pending Calculon configuration changes.
The initial username is `admin`; retrieve the generated password on
the host with `sudo cat /var/lib/grafana/admin-password`. Change it after the
first login. The password file retains the initial password after a change;
Grafana's database stores the current password. Keep the separately generated
`/var/lib/grafana/secret-key` with backups of the Grafana database.

The provisioned Calculon Overview dashboard shows CPU and GPU power, host
utilization, memory, filesystems, network traffic, service resource usage, and
exporter health. Separate hardware and service dashboards show more detail,
including service journal logs. Prometheus also collects NVIDIA, SMART, ZFS,
systemd service, container, and Caddy metrics for 30 days. SMART polling every
five minutes may wake sleeping drives.

Grafana Explore can query systemd journal logs in the Loki datasource, for
example `{job="systemd-journal", unit="sonarr.service"}`. Loki retains logs
for seven days. Logs can contain sensitive application data; Grafana access
allows users to read them. Monitoring services bind to loopback, and Grafana is
exposed through the existing LAN/Tailscale Caddy route over HTTP.

The VS Code workspace includes a read-only Grafana MCP server. Create a Grafana
service account with the Viewer role and generate a token, then start `grafana`
from **MCP: List Servers** and enter the token in the password prompt. The token
is stored by VS Code, not in this repository. Requests to Grafana use the
existing HTTP route, so the token and query results are not encrypted on the
network; use a trusted network or Tailscale connection.

CPU package power is derived from the kernel energy counter and GPU power from
the NVIDIA driver. They do not measure total wall power or PSU losses. Measuring
the rest of the machine requires a separate wall-power meter. Service metrics
and logs do not include every application's internal statistics; those require
application-specific exporters and credentials.

Calculon publishes CPU package and GPU power to Home Assistant's MQTT broker at
`192.168.1.233:1883` using the `calculon` broker login. MQTT discovery creates
power sensors, which become unavailable if readings stop. Set the broker login's
password in the `calculon_mqtt_password` SOPS secret before rebuilding. The MQTT
connection uses unencrypted LAN traffic.

## TeslaMate

TeslaMate has no built-in authentication. It listens on loopback only and has no
Caddy or Cloudflare route. After rebuilding Calculon, open an SSH tunnel from
the machine running your browser:

```bash
ssh -N -L 127.0.0.1:4000:127.0.0.1:4000 -p 2222 julian@calculon.home
```

Open <http://localhost:4000> and follow the
[TeslaMate token guide](https://docs.teslamate.org/docs/installation/tokens) to
sign in. In **Settings > URLs**, set the Web App URL to `http://localhost:4000`
and the Dashboards URL to `http://calculon.home/grafana/`. The **TeslaMate**
dashboards use your existing Grafana login and a read-only database role.
Grafana users with access to the datasource can read driving and charging data.

The generated `teslamate_env` SOPS secret includes the database password,
release cookie, and token encryption key. Keep the encryption key with your
TeslaMate database backups; it is required to decrypt the stored tokens.

## Required Secrets

Application secrets are encrypted in `hosts/calculon/secrets.yaml`. The file is
encrypted to both Calculon's SSH host key and Julian's age key declared in
`.sops.yaml`; only the encrypted file is committed. Edit it on Calculon with:

```bash
nix-shell
sops hosts/calculon/secrets.yaml
sudo nixos-rebuild switch --flake .#calculon
```

Replace every `REPLACE_ME` value before enabling its service. The administrator
identity is stored at `~/.config/sops/age/keys.txt`; keep an off-host backup of
that file with mode `0600`. Calculon decrypts during activation with
`/etc/ssh/ssh_host_ed25519_key`, so preserve that key across hostname changes
and reinstallations.

### SABnzbd

SABnzbd's public settings are declared in `services/sabnzbd.nix`; credentials
and generated API keys are provided by the `sabnzbd_ini` SOPS value. Replace
both provider placeholders before switching the configuration:

```ini
[misc]
api_key = GENERATED_VALUE
nzb_key = GENERATED_VALUE

[servers]
[[news.newshosting.com]]
username = REPLACE_ME
password = REPLACE_ME
[[newshosting.tweaknews.eu]]
username = REPLACE_ME
password = REPLACE_ME
```

The NixOS module merges the existing writable runtime configuration first,
then the declared public settings, then this secret overlay. Public and secret
values therefore remain declarative while SABnzbd can persist operational state
such as quota tracking. Change credentials in SOPS rather than through the web
interface.

### Doplarr

Set up Sonarr and Radarr first, then copy their API keys from **Settings >
General > Security**. Create a Discord application and bot in the Discord
Developer Portal, install it in the target server, and set `doplarr_env` to:

```dotenv
DOPLARR_DISCORD_TOKEN=REPLACE_ME
RADARR_API_KEY=REPLACE_ME
SONARR_API_KEY=REPLACE_ME
SONARR_ANIME_API_KEY=REPLACE_ME
```

Doplarr expects the `1080p Balanced` quality profile in Radarr and both Sonarr
instances. Configure `/mnt/data/tv` in Sonarr and `/mnt/data/anime` in Sonarr
Anime.

### Notifiarr

Link the Notifiarr account to Discord at <https://notifiarr.com>, add the
server, copy the API key from the profile page, and set `notifiarr_env` to:

```dotenv
DN_API_KEY=REPLACE_ME
```

Optional per-application checks can be added to
`/etc/notifiarr/notifiarr.conf`. That file and Notifiarr's generated client
state persist under `/etc/notifiarr`.

### Glance Credentials

Set `glance_env` to the required Sonarr, Radarr, Prowlarr, SABnzbd, and UniFi
values. These credentials were previously committed in `services/glance.nix`,
so rotate the exposed values; moving them into SOPS does not remove them from
Git history. UniFi is an external dependency and is not hosted by Calculon.

## First-Run Setup

Complete these steps in order after the first successful system deployment.

### 1. Verify Administrative Access

Verify SSH before closing the local console:

```bash
ssh -p 2222 julian@calculon.home
```

Authenticate the host to the tailnet and verify its assigned address:

```bash
sudo tailscale up
tailscale status
```

### 2. Create Local Credentials

Replace the SOPS placeholders documented above. Keep a credential-dependent
service disabled until its values are configured.

Create the separate Samba password for the existing NixOS user:

```bash
sudo smbpasswd -a julian
```

### 3. Configure the Media Stack

Open Plex at `http://calculon.home:32400/web`, sign in, claim the server, and
add the movie, TV, anime, and music directories under `/mnt/data`.

Hardware-accelerated transcoding requires Plex Pass. In **Settings > Server >
Transcoder**, enable advanced settings and select **Use hardware acceleration
when available**. After rebuilding and rebooting, verify the driver with
`nvidia-smi`; during a forced transcode, Plex's dashboard should show `(hw)`
next to the video stream.

Open SABnzbd at `http://calculon.home/sabnzbd`. Confirm both SOPS-configured
Usenet servers and the complete/incomplete directories, then use its preserved
API key for integrations.

Configure the Arr applications:

- Sonarr: add `/mnt/data/tv` as its root folder.
- Sonarr Anime: open `http://calculon.home/sonarr-anime` and add
  `/mnt/data/anime` as its root folder.
- Radarr: add `/mnt/data/movies` as a root folder.
- Lidarr: add `/mnt/data/music` as a root folder.
- Prowlarr: add indexers and connect both Sonarr instances, Radarr, and Lidarr.
- Both Sonarr instances and Radarr: add SABnzbd as the download client.
- Bazarr: connect Sonarr and Radarr, then select subtitle languages and
  providers.
- Profilarr: connect both Sonarr instances and Radarr, then sync the desired
  profiles.

### 4. Enable External Integrations

Populate the Doplarr environment file with the resulting Sonarr and Radarr
keys, restart Doplarr, and verify its Discord commands.

Add the Notifiarr API key, restart its container, and configure any desired
Arr, SABnzbd, and Plex checks.

Configure Cloudflare Tunnel ingress in the Cloudflare dashboard for only the
routes intended to be public. The repository supplies the tunnel process but
does not declare its remote ingress policy.

### 5. Create Application Accounts

- Navidrome: create the first administrator account.
- Audiobookshelf: create the first administrator and add audiobook library
  directories.
- Homebox: register the initial account. Afterwards, set
  `HBOX_OPTIONS_ALLOW_REGISTRATION = "false"` in `services/homebox.nix` and
  rebuild if public registration is no longer wanted.
- Tracearr: create the owner account, then connect Plex using
  `http://host.containers.internal:32400` as the server URL.

### Calibre-Web

Open <http://calculon.home/calibre> after rebuilding. Sign in with Calibre-Web's
initial `admin` / `admin123` credentials and change the password immediately.

The configuration creates a managed Calibre library at
`/mnt/data/ebooks/calibre-web`, with group access for `services`. Before
Calibre-Web starts, `calibre-library-init.service` uses `calibredb` to create a
valid empty `metadata.db` only if one does not already exist. Existing
databases are preserved. The service waits for the library filesystem to mount.

Upload books through Calibre-Web or import them using Calibre tools; copying
ebook files into the directory alone does not add them to the database.
Existing ebooks elsewhere under `/mnt/data/ebooks` are not moved or imported
automatically. Back up the entire managed library together with Calibre-Web's
application state under `/var/lib/calibre-web`.

The shared package overlay temporarily patches a `pyopenjtalk-plus` test to
accept Cython's alternative `TypeError` wording. This dependency is pulled in
by Calibre's Piper text-to-speech support; its full test suite remains enabled.
Remove the workaround in `overlays/default.nix` once the pinned upstream package
accepts both messages.

The overlay also ensures Calibre's Speech Dispatcher dependency has a native
Python 3.14 interpreter and explicitly enables its Python bindings, which would
otherwise be silently omitted under `strictDeps`.

### RomM

After rebuilding, open <http://calculon.home:8085> and complete the setup
wizard to create the first administrator. RomM runs in Podman with a dedicated
MariaDB container; the database has no published host port. RomM's web port is
published directly, not through Caddy. Keep it on private networking and do not
forward port `8085` from the router.

The library root is `/mnt/data/roms`, mounted at `/romm/library`. Use RomM's
default layout (the repeated `roms` directory is intentional):

```text
/mnt/data/roms/roms/snes/game.sfc
/mnt/data/roms/roms/psx/game.chd
/mnt/data/roms/bios/psx/scph1001.bin
```

Add your own legally obtained games and any required firmware using platform
folder names from the [RomM folder structure guide](https://docs.romm.app/latest/getting-started/folder-structure/),
then scan the library from the web interface. The shared `services` group has
access to the library directories.

On first start, `romm-init.service` generates the database passwords and
authentication key under `/var/lib/romm/secrets`. The directory is root-only
and its environment files have mode `0600`; no credentials enter Git or the
Nix store. These files are reused on subsequent starts. Do not delete them or
change database passwords only in the environment files: an initialized
MariaDB database retains its existing passwords.

Hasheous metadata lookup is enabled without credentials. To configure additional
providers, add their environment variables to
`/var/lib/romm/secrets/romm.env` using `sudoedit`, preserving `DB_PASSWD` and
`ROMM_AUTH_SECRET_KEY`, then restart RomM:

```bash
sudo systemctl restart podman-romm.service
```

See the [metadata provider guide](https://docs.romm.app/latest/getting-started/metadata-providers/)
for available providers and credentials.

Back up the library, all of `/var/lib/romm` (secrets, uploaded saves/states in
`assets`, and application settings in `config`), and the Podman named volumes
`romm-mysql`, `romm-resources`, and `romm-redis-data`. Use a MariaDB dump or stop
both `podman-romm.service` and `podman-romm-db.service` before copying database
files. Restore credentials together with the matching database. Image updates
are declared in [services/romm.nix](./services/romm.nix); back up before changing
RomM versions or the MariaDB release series.

## Rebuilding

From the repository root on Calculon:

```bash
nix-shell
sudo nixos-rebuild dry-run --flake .#calculon
sudo nixos-rebuild switch --flake .#calculon
home-manager switch --flake .#julian@calculon
```

The flake's `deploy-rs` output does not currently define a Calculon node, so the
documented deployment path is a local `nixos-rebuild` over SSH.

Useful health checks after a rebuild:

```bash
sudo systemctl --failed
zpool status
curl --fail http://calculon.home/dashboard >/dev/null
```

## Replacement-Hardware Installation

> [!CAUTION]
> The Disko command below destroys all data on the three explicitly declared
> 8 TB data disks. It does not repartition the system SSD. Verify every stable
> device ID and restore requirement before running it.

### 1. Install and Boot NixOS

Install a minimal NixOS system on the SSD, boot it, and enable SSH. The checked-in
hardware configuration contains UUIDs from this installation and must be
regenerated if the SSD is reinstalled or replaced.

### 2. Clone the Configuration

Clone this repository and enter its development shell:

```bash
git clone https://github.com/jpinz/nix-config.git
cd nix-config
nix-shell
```

### 3. Verify the Device Map

Confirm the model, serial number, and `/dev/disk/by-id` link for every disk:

```bash
lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS
ls -l /dev/disk/by-id/ata-*
```

### 4. Bootstrap ZFS

Before creating the pool from a stock NixOS installation, add these settings to
`/etc/nixos/configuration.nix`:

```nix
boot.supportedFilesystems = [ "zfs" ];
networking.hostId = "c1f22144";
```

Boot into the resulting generation and verify that the ZFS module and tools are
available:

```bash
sudo nixos-rebuild boot
sudo reboot
sudo modprobe zfs
command -v zpool
```

### 5. Create and Mount a New Tank

After confirming that all three existing XFS filesystems are disposable,
partition, format, and mount only the data disks declared in Disko:

```bash
sudo nix --extra-experimental-features "nix-command flakes" \
  run github:nix-community/disko -- \
  --mode destroy,format,mount ./hosts/calculon/disko.nix
```

### 6. Activate Calculon

Activate the host configuration and reboot. Services requiring credentials
remain disabled until their SOPS, environment, or password files are configured:

```bash
sudo nixos-rebuild switch --flake .#calculon
reboot
```

Complete the required secrets and first-run setup above. Secrets and service
databases under `/etc` and `/var/lib` are not recreated by the flake.

### 7. Complete the Cutover

After the old host is powered off permanently, change
`networking.hostName` from `nixos` to `calculon`, rebuild, and update the DHCP or
DNS reservation for `calculon.home`. Keep the replacement host's ZFS host ID
`c1f22144` unchanged.

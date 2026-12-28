{ pkgs, lib, ... }:
let
  containerNames = [
    "plex"
    "qbittorrent"
    "prowlarr"
    "sonarr"
    "radarr"
    "bazarr"
    "jellyfin"
    "seerr"
  ];

  qbittorrentPeerPort = "51104";

  # The network must have IPv6 so qBittorrent announces an address that is
  # reachable from outside (IPv4 is behind CGNAT). Docker cannot enable IPv6 on
  # an existing network, so an IPv4-only one is recreated.
  ensureServarrNetwork = pkgs.writeShellScript "ensure-servarr-network" ''
    set -euo pipefail

    docker=${pkgs.docker}/bin/docker
    ipv6Enabled=$($docker network inspect --format '{{.EnableIPv6}}' servarr_network 2>/dev/null || true)

    if [ "$ipv6Enabled" = "true" ]; then
      exit 0
    fi

    if [ "$ipv6Enabled" = "false" ]; then
      $docker network rm servarr_network
    fi

    $docker network create --ipv6 --subnet fd00:dead:cafe::/64 servarr_network
  '';
in
{
  virtualisation.oci-containers = {
    backend = "docker";
    containers = {
      plex = {
        image = "plexinc/pms-docker:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        ports = [ "32400:32400/tcp" ];
        volumes = [
          "/srv/configs/servarr/plexmediaserver:/config"
          "/media/all/servarr:/media"
        ];
        extraOptions = [
          "--network=servarr_network"
          "--device=/dev/dri:/dev/dri"
        ];
      };

      qbittorrent = {
        image = "lscr.io/linuxserver/qbittorrent:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        environment = {
          WEBUI_PORT = "8180";
        };
        ports = [
          # WebUI: IPv4 only, so it is never published on a public IPv6 address.
          "0.0.0.0:8180:8180"
          # Peers: IPv6 only, the router must allow this port inbound.
          "[::]:${qbittorrentPeerPort}:${qbittorrentPeerPort}/tcp"
          "[::]:${qbittorrentPeerPort}:${qbittorrentPeerPort}/udp"
        ];
        volumes = [
          "/srv/configs/servarr/qbittorrent:/config"
          "/media/all/servarr/downloads:/media/downloads"
        ];
        extraOptions = [ "--network=servarr_network" ];
      };

      prowlarr = {
        image = "ghcr.io/linuxserver/prowlarr:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        ports = [ "9696:9696" ];
        volumes = [ "/srv/configs/servarr/prowlarr:/config" ];
        extraOptions = [ "--network=servarr_network" ];
      };

      sonarr = {
        image = "ghcr.io/linuxserver/sonarr:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        ports = [ "8989:8989" ];
        volumes = [
          "/srv/configs/servarr/sonarr:/config"
          "/media/all/servarr:/media"
        ];
        extraOptions = [ "--network=servarr_network" ];
      };

      radarr = {
        image = "ghcr.io/linuxserver/radarr:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        ports = [ "7878:7878" ];
        volumes = [
          "/srv/configs/servarr/radarr:/config"
          "/media/all/servarr:/media"
        ];
        extraOptions = [ "--network=servarr_network" ];
      };

      bazarr = {
        image = "ghcr.io/linuxserver/bazarr:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        ports = [ "6767:6767" ];
        volumes = [
          "/srv/configs/servarr/bazarr:/config"
          "/media/all/servarr:/media"
        ];
        extraOptions = [ "--network=servarr_network" ];
      };

      jellyfin = {
        image = "lscr.io/linuxserver/jellyfin:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        ports = [ "8096:8096" ];
        volumes = [
          "/srv/configs/servarr/jellyfin:/config"
          "/media/all/servarr:/media"
        ];
        extraOptions = [
          "--network=servarr_network"
          "--device=/dev/dri:/dev/dri"
        ];
      };

      seerr = {
        image = "ghcr.io/seerr-team/seerr:latest";
        environmentFiles = [ "/srv/configs/servarr/.env" ];
        ports = [ "5055:5055" ];
        volumes = [ "/srv/configs/servarr/seerr:/app/config" ];
        extraOptions = [
          "--init"
          "--network=servarr_network"
        ];
      };
    };
  };

  systemd.services =
    {
      docker-network-servarr-network = {
        description = "Create docker network servarr_network";
        after = [ "docker.service" ];
        wants = [ "docker.service" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${ensureServarrNetwork}";
        };
      };
    }
    // lib.genAttrs (map (name: "docker-${name}") containerNames) (_: {
      after = [
        "docker.service"
        "docker-network-servarr-network.service"
        "media-all.mount"
      ];
      wants = [
        "docker.service"
        "docker-network-servarr-network.service"
        "media-all.mount"
      ];
      requires = [
        "docker-network-servarr-network.service"
        "media-all.mount"
      ];
    });

  systemd.tmpfiles.rules = [
    "d /srv/configs/servarr 0755 root root -"
  ];
}

{
  config,
  lib,
  pkgs,
  ...
}:
let
  data_path = "${config.home.homeDirectory}/.homelab/qbittorrent";
  download_path = config.settings.mediaPaths.downloads;
  lan_ip = "192.168.1.110";

  /**
    Lets the LAN use the Web UI without a password.

    Rootless podman's port forwarder hides the real client: every connection
    through the published port arrives from the container's own address. So the
    bypass covers that address alone, and what limits it to the LAN is the
    published port being bound to `lan_ip`. Sonarr and Radarr connect from
    their own container addresses and still log in with the password.

    With no password, the host names are what stops a website from reaching the
    Web UI through the browser (DNS rebinding), so only known ones are accepted.

    Runs at every container start, before qBittorrent reads its config, because
    podman can hand the container a new address each time.
  */
  webUiAccess = pkgs.writeScript "qbittorrent-web-ui-access" ''
    #!/bin/bash
    conf=/config/qBittorrent/qBittorrent.conf
    ip=$(hostname -i | awk '{print $1}')

    grep -q '^\[WebUI\]' "$conf" || printf '\n[WebUI]\n' >> "$conf"
    # The image's first-run config still has the old `WebUI\` key names.
    sed -i -E \
      -e '/^(WebUI\\)?(AuthSubnetWhitelist|AuthSubnetWhitelistEnabled|ServerDomains)=/d' \
      -e "/^\[WebUI\]/a AuthSubnetWhitelist=$ip/32\nAuthSubnetWhitelistEnabled=true\nServerDomains=\"${lan_ip};homelab.local;qbittorrent\"" \
      "$conf"
  '';
in
with lib;
{
  config = mkIf config.features.homelab.entertainment.qbittorrent.enable {
    systemd.user.tmpfiles.rules = [
      "d %h/.homelab/qbittorrent 0700 - - -"
      "d %h/.homelab/qbittorrent/config 0755 - - -"
    ];

    services.podman.containers.qbittorrent = {
      image = "lscr.io/linuxserver/qbittorrent:latest";
      autoUpdate = "registry";
      network = [ "entertainment-network" ];

      environment = {
        PUID = "1000";
        PGID = "1000";
        # if you want to change the host port, make sure the container port is the same
        # just mapping host to a different container port won't work
        WEBUI_PORT = "8001";
        TORRENTING_PORT = "6881";
      };

      volumes = [
        "${data_path}/config:/config"
        "${download_path}:/downloads:z"
        "${webUiAccess}:/custom-cont-init.d/web-ui-access:ro"
      ];

      ports = [
        "${lan_ip}:8001:8001"
        "6881:6881"
        "6881:6881/udp"
      ];

      extraPodmanArgs = [
        "--userns=keep-id"
        "--tz=local"
        "--stop-timeout 10"
      ];
    };
  };
}

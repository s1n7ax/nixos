{ ... }:
{
  settings = {
    frigateStoragePath = "/storage";
    mediaStoragePath = "/storage-hdd";
  };

  features = {
    desktop.dconf.enable = true;

    virtualization = {
      podman.enable = true;
    };

    security.gpg.enable = true;

    hardware = {
      firmware.enable = true;
    };

    network = {
      ssh = {
        enable = true;
        agent.enable = true;
      };
      mdns.enable = true;
      tailscale.enable = true;
      monitoring.enable = true;
    };

    tools = {
      downloading.enable = true;
      tmux.enable = true;
    };

    development = {
      git.enable = true;
      github.enable = true;
      nix.enable = true;
      javascript.enable = true;
      ai = {
        enable = true;
        claude.enable = true;
        pi.enable = true;
        mcp = {
          home-assistant.enable = true;
        };
      };
    };

    homelab = {
      frigate.enable = true;
      mqtt.enable = true;
      home-assistant.enable = true;
      wyoming-piper.enable = true;
      wyoming-whisper.enable = true;
      z2m.enable = true;
      dongle-m-serial-log.enable = true;
      adguard.enable = true;
      node-red.enable = false;
      paperless.enable = true;
      dongle-m-reboot-monitor.enable = true;
      sprintmind.enable = true;
      backup.enable = true;
      beszel.enable = true;
      pairdrop.enable = false;
      homepage.enable = false;

      entertainment = {
        enable = true;
        jellyfin.enable = true;
        prowlarr.enable = true;
        sonarr.enable = true;
        radarr.enable = true;
        qbittorrent.enable = true;
      };
    };
  };
}

{
  config,
  lib,
  pkgs,
  ...
}:
# The stats dashboard: Beszel's hub (history and web page) and agent (reads the
# server's load, disks and the user's containers).
#
#   http://192.168.1.110:8090            on the LAN
#   https://homelab.tail73fb28.ts.net    on the tailnet; the one to install on a
#                                        phone, as a full-screen app needs https
#
# Anyone there can look, without a login, and nobody can change anything: the
# hub listens on loopback, and Caddy passes reads only (beszel/Caddyfile).
#
# Needs `beszel/token` in nix-secrets: random text of 9 to 64
# characters, e.g. `openssl rand -hex 32`. It pairs the agent with the hub, and
# a shorter one keeps the hub from starting again.
#
# Stopped containers stay listed because of
# system/home-manager/self-hosted-services/keep-stopped-containers.nix.
let
  username = config.settings.username;
  hub = config.services.beszel.hub;
  scripts = pkgs.callPackage ./beszel/scripts.nix { };

  port = 8090;
  viewer = "viewer@homelab.local";
  publicKey = "/run/beszel-hub/key.pub";
  tokenSecret = "beszel/token";

  drives = lib.filter (path: path != null) [
    config.settings.frigateStoragePath
    config.settings.mediaStoragePath
  ];

  tailscale = lib.getExe config.services.tailscale.package;
in
{
  config = lib.mkIf config.features.homelab.beszel.enable {
    sops.secrets.${tokenSecret} = {
      owner = username;
      restartUnits = [ "beszel-agent.service" ];
    };

    # Beszel deletes a system that is missing here, with its history: never
    # change the name, host or port.
    sops.templates."beszel-config.yml" = {
      owner = "beszel-hub";
      restartUnits = [ "beszel-hub.service" ];
      content = ''
        systems:
          - name: homelab
            host: localhost
            port: 45876
            token: "${config.sops.placeholder.${tokenSecret}}"
            users:
              - ${viewer}
      '';
    };

    # Not the module's DynamicUser, so that a backup finds the data under a
    # plain path and a restore gives it back to its owner.
    users.users.beszel-hub = {
      isSystemUser = true;
      group = "beszel-hub";
    };
    users.groups.beszel-hub = { };

    services.beszel.hub = {
      enable = true;
      package = scripts.beszel;
      port = 8091;
      environment = {
        AUTO_LOGIN = viewer;
        DISABLE_PASSWORD_AUTH = "true";
        # Container logs and configuration, which can hold secrets.
        CONTAINER_DETAILS = "false";
        # The agent connects to the hub, never the other way around.
        DISABLE_SSH = "true";
      };
    };

    systemd.services.beszel-hub.serviceConfig = {
      DynamicUser = lib.mkForce false;
      Group = "beszel-hub";
      # The module's `history-sync` is gone in 0.22.0.
      ExecStartPre = lib.mkForce (
        lib.escapeShellArgs [
          (lib.getExe scripts.hub-prepare)
          viewer
          config.sops.templates."beszel-config.yml".path
          publicKey
        ]
      );
    };

    services.beszel.agent = {
      enable = true;
      package = scripts.beszel;
      environment = {
        HUB_URL = "http://127.0.0.1:${toString hub.port}";
        KEY_FILE = publicKey;
        TOKEN_FILE = config.sops.secrets.${tokenSecret}.path;
        DISABLE_SSH = "true";
        DOCKER_STOPPED_CONTAINERS = "true";
        DOCKER_IMAGE_CHECK = "false";
        SKIP_GPU = "true";
        SKIP_SYSTEMD = true;
      };
    };

    systemd.services.beszel-agent = {
      # The hub's start writes the key the agent reads.
      wants = [ "beszel-hub.service" ];
      after = [ "beszel-hub.service" ];
      serviceConfig = {
        # The user's own Podman socket. The system's, which the user's groups
        # would open, amounts to root, so it is out of reach.
        DynamicUser = lib.mkForce false;
        User = lib.mkForce username;
        InaccessiblePaths = [ "-/run/podman" ];
        StateDirectory = "beszel-agent";
        ExecStart = lib.mkForce (lib.escapeShellArgs ([ (lib.getExe scripts.agent-run) ] ++ drives));
        # It also exits when a drive comes or goes.
        Restart = lib.mkForce "always";
        RestartSec = lib.mkForce 5;
      };
    };

    services.caddy = {
      enable = true;
      virtualHosts.":${toString port}".extraConfig = builtins.readFile ./beszel/Caddyfile;
    };

    # Serve only, never Funnel: that would put it on the internet.
    systemd.services.beszel-tailscale-serve = lib.mkIf config.features.network.tailscale.enable {
      description = "Stats dashboard on the tailnet";
      wantedBy = [ "multi-user.target" ];
      wants = [ "tailscaled.service" ];
      after = [ "tailscaled.service" ];
      # Fails until the server is signed in to the tailnet.
      startLimitIntervalSec = 0;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${tailscale} serve --bg --https=443 http://127.0.0.1:${toString port}";
        ExecStop = "${tailscale} serve --https=443 off";
        TimeoutStartSec = 60;
        Restart = "on-failure";
        RestartSec = 30;
      };
    };
  };
}

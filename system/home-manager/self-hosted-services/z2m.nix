{
  config,
  lib,
  pkgs,
  ...
}:
let
  data_path = "${config.home.homeDirectory}/.homelab/z2m";
  network_key = config.sops.placeholder."z2m/network_key";
  permit_join_forever = pkgs.writeText "permit_join_forever.js" ''
    /**
     * This extension is NOT recommended but unfortunately necessary
     * for some devices to work properly (like Livolo). Use with caution
     * as this will make it very easy for someone to hack your Zigbee network!
     * https://github.com/Koenkk/zigbee2mqtt/issues/25626
     */
    const NS = 'ext:permit-join-forever';

    class PermitJoinForeverExtension {
        constructor(zigbee, mqtt, state, publishEntityState, eventBus, enableDisableExtension, restartCallback, addExtension, settings, logger) {
            this.logger = logger;
            this.zigbee = zigbee;
        }

        start() {
            this.logger.warning('Permitting joining forever, only use this extension when strictly necessary!', NS);
            this.zigbee.permitJoin(254);
            this.interval = setInterval(() => {
                this.zigbee.permitJoin(254);
            }, 240 * 1000);
        }

        stop() {
            clearInterval(this.interval);
        }
    }

    module.exports = PermitJoinForeverExtension;
  '';
  # Mounted straight from the store, not via a home.file symlink: the symlink's
  # target changes on every home-manager switch, leaving a running container's
  # mount pointing at a path that no longer exists.
  configuration = pkgs.writeText "configuration.yaml" ''
    version: 5
    mqtt:
      base_topic: zigbee2mqtt
      server: mqtt://mqtt:1883
    serial:
      port: tcp://192.168.1.77:6638
      baudrate: 115200
      adapter: ember
      rtscts: false
    advanced:
      log_level: info
      channel: 25
      transmit_power: 20
      last_seen: ISO_8601
      network_key: '!/app/secrets/secret.yaml network_key'
      pan_id: 27259
      ext_pan_id: [200, 189, 37, 39, 41, 120, 164, 152]
    availability:
      enabled: true
      active:
        timeout: 10
      passive:
        timeout: 1500
    frontend:
      enabled: true
      port: 8080
    homeassistant:
      enabled: true
    devices: devices.yaml
  '';
in
with lib;
{
  config = mkIf config.features.homelab.z2m.enable {
    systemd.user.tmpfiles.rules = [
      "d %h/.homelab/z2m 0700 - - -"
    ];

    services.podman.networks.z2m-network = {
      autoStart = true;
      driver = "bridge";
    };

    services.podman.containers.z2m = {
      image = "ghcr.io/koenkk/zigbee2mqtt:latest";
      autoUpdate = "registry";
      network = [
        "mqtt-network"
        "z2m-network"
      ];
      extraPodmanArgs = [
        "--group-add=keep-groups"
        "--tz=local"
      ];
      volumes = [
        "${data_path}:/app/data"
        "${configuration}:/app/data/configuration.yaml:ro"
        "${config.sops.templates."secret.yaml".path}:/app/secrets/secret.yaml"
        "/run/udev:/run/udev:ro"
      ];
      ports = [ "8080:8080" ];
    };

    sops.templates."secret.yaml" = {
      content = ''
        network_key: ${network_key}
      '';
    };

    home.activation.z2mExtensions = lib.hm.dag.entryAfter [ "writeBoundary" ] (
      if config.features.homelab.z2m.permit_join_forever then
        ''
          $DRY_RUN_CMD mkdir -p ${data_path}/external_extensions
          $DRY_RUN_CMD cp -f ${permit_join_forever} ${data_path}/external_extensions/permit_join_forever.js
        ''
      else
        ''
          $DRY_RUN_CMD rm -f ${data_path}/external_extensions/permit_join_forever.js
        ''
    );
  };
}

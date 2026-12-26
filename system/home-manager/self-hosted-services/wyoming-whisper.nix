{ config, lib, ... }:
let
  data_path = "${config.home.homeDirectory}/.homelab/wyoming-whisper";
in
with lib;
{
  config = mkIf config.features.homelab.wyoming-whisper.enable {
    systemd.user.tmpfiles.rules = [
      "d %h/.homelab/wyoming-whisper 0700 - - -"
    ];

    services.podman.containers.wyoming-whisper = {
      image = "docker.io/rhasspy/wyoming-whisper:latest";
      autoUpdate = "registry";
      network = [ "home-assistant-network" ];
      volumes = [ "${data_path}:/data" ];
      extraPodmanArgs = [ "--tz=local" ];
      # base-int8 keeps transcription around a second or two on the server's N100 CPU.
      exec = "--model base-int8 --language en";
    };
  };
}

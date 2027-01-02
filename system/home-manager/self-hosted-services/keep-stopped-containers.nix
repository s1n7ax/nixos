{ config, lib, ... }:
# Keeps a container when it stops, so the stats dashboard (Beszel, in
# system/nixos/self-hosted-services/beszel.nix) can list it as stopped.
#
# Quadlet runs every container with `--rm` and removes it when its service
# stops. Here the service only stops it, and removes the old one just before
# it runs a new one.
let
  podman = lib.getExe config.services.podman.package;
  enabled = config.features.homelab.beszel.enable;
in
{
  # Declared again, which merges with home-manager's own declaration, to reach
  # every container without naming them.
  options.services.podman.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        # Quadlet puts these after its own `--rm`, and the last one wins.
        config.extraPodmanArgs = lib.mkIf enabled [ "--rm=false" ];
      }
    );
  };

  config = lib.mkIf enabled {
    # A drop-in, as quadlet only adds to these commands. Its ExecStartPre runs
    # after the unit's own, so a container that waits for the media drive stays
    # listed. `-v` also removes the old container's anonymous volumes.
    xdg.configFile = lib.mapAttrs' (
      name: _:
      lib.nameValuePair "systemd/user/podman-${name}.service.d/50-keep-stopped.conf" {
        text = ''
          [Service]
          ExecStartPre=${podman} rm -v -f -i ${name}
          ExecStop=
          ExecStop=${podman} stop -i ${name}
          ExecStopPost=
          ExecStopPost=-${podman} stop -i ${name}
        '';
      }
    ) config.services.podman.containers;
  };
}

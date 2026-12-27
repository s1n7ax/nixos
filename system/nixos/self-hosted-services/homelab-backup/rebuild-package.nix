{
  lib,
  writeShellApplication,
  coreutils,
  requestFile,
  flake,
}:
writeShellApplication {
  name = "homelab-rebuild";
  # sudo and nixos-rebuild come from the system's PATH.
  runtimeInputs = [ coreutils ];
  text = ''
    export HOMELAB_BACKUP_REQUEST_FILE=${lib.escapeShellArg requestFile}
    export HOMELAB_REBUILD_FLAKE=${lib.escapeShellArg flake}
  ''
  + builtins.readFile ./homelab-rebuild.sh;
}

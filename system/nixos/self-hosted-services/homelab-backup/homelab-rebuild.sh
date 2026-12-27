# homelab-rebuild: nixos-rebuild that first asks whether to back up the
# homelab to Dropbox. The `nixos-rebuild` alias runs it; `sudo nixos-rebuild`
# still runs the real one, without a backup.
#
#   homelab-rebuild [nixos-rebuild arguments]
#
# With no arguments it runs `switch --flake <HOMELAB_REBUILD_FLAKE>`. It asks
# only for actions that apply a configuration (switch, test, boot). A yes
# creates the request file the pre-switch check (homelab-backup) looks for;
# the file is removed afterwards whatever happens, so a later rebuild or
# nixos-clean never backs up by accident.
#
# Environment (set by the NixOS module):
#   HOMELAB_BACKUP_REQUEST_FILE  the request file
#   HOMELAB_REBUILD_FLAKE        flake to rebuild when given no arguments

request_file=${HOMELAB_BACKUP_REQUEST_FILE:?}

if [ "$#" -eq 0 ]; then
  set -- switch --flake "${HOMELAB_REBUILD_FLAKE:?}"
fi

applies=false
for arg in "$@"; do
  case $arg in
    switch | test | boot)
      applies=true
      break
      ;;
  esac
done

backup=false
if [ "$applies" = true ]; then
  read -r -p "Back up the homelab to Dropbox before rebuilding? [y/N] " answer </dev/tty
  case $answer in
    [yY] | [yY][eE][sS]) backup=true ;;
  esac
fi

cleanup() {
  if [ -e "$request_file" ]; then
    sudo rm -f -- "$request_file"
  fi
}
trap cleanup EXIT
cleanup

if [ "$backup" = true ]; then
  sudo touch -- "$request_file"
fi

sudo nixos-rebuild "$@"

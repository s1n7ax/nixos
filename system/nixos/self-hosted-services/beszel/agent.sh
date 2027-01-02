# beszel-agent-run: run the Beszel agent with the drives that are mounted now,
# and exit when one comes or goes, so that systemd starts it again.
#
#   beszel-agent-run <mount point>...
#
# A drive that is off is left out rather than listed: its automount point
# blocks whoever reads it for up to a minute, which would stall every other
# reading too. findmnt only reads the kernel's mount table, and `noautofs`
# skips the automount point itself.
#
# Environment:
#   STATE_DIRECTORY           where the agent keeps its fingerprint
#   BESZEL_DRIVE_CHECK_SECS   how often to look at the drives (default: 10)

mounted_drives() {
  local path drives=()
  for path in "$@"; do
    if findmnt --noheadings --types noautofs --mountpoint "$path" >/dev/null; then
      # <mount point>__<name shown>
      drives+=("${path}__$(basename "$path")")
    fi
  done
  (
    IFS=,
    echo "${drives[*]}"
  )
}

# The hub refuses a known server whose fingerprint changed. A fixed one lets a
# backup restored on a new machine pair again. Shorter than 9 characters keeps
# the hub from starting.
printf 'homelab-server' >"${STATE_DIRECTORY:?}/fingerprint"

DATA_DIR=$STATE_DIRECTORY
DOCKER_HOST=${DOCKER_HOST:-unix:///run/user/$(id -u)/podman/podman.sock}
EXTRA_FILESYSTEMS=$(mounted_drives "$@")
export DATA_DIR DOCKER_HOST EXTRA_FILESYSTEMS
echo "drives: ${EXTRA_FILESYSTEMS:-none}"

beszel-agent &

while [ "$(mounted_drives "$@")" = "$EXTRA_FILESYSTEMS" ]; do
  sleep "${BESZEL_DRIVE_CHECK_SECS:-10}"
done &
watcher=$!

# Whichever ends first ends the service; systemd stops the other one.
wait -n -p ended
[ "$ended" != "$watcher" ] || echo "a drive came or went; restarting"

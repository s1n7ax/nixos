# Tests the busy signals of `power-profile can-sleep` that need no hardware
# (DigiKam's Import window and disk throughput, next to the others) and
# power-watch's disk sampling, against fake data: a fake /proc and /sys, and
# fake pgrep, busctl, logger and systemctl on PATH. Run by the flake check
# `power-profile` (in the Nix sandbox, which has no session bus).
set -euo pipefail

t=$(mktemp -d)

fail() {
  echo "FAIL: $*" >&2
  exit 1
}
pass() {
  echo "ok: $*"
}

# --- power-watch: disk sampling ----------------------------------------------

# Sourced in a subshell: power-watch.sh defines its functions and returns.
(
  mkdir -p "$t/proc/net" "$t/sys/class/net/eth0/statistics" "$t/watch"
  for d in nvme0n1 sda loop0 dm-0 zram0; do
    mkdir -p "$t/sys/block/$d"
  done
  mkdir -p "$t/sys/devices/nvme0" "$t/sys/devices/sda"
  ln -s ../../devices/nvme0 "$t/sys/block/nvme0n1/device"
  ln -s ../../devices/sda "$t/sys/block/sda/device"
  printf 'Iface\tDestination\tGateway\tFlags\tRefCnt\tUse\tMetric\tMask\tMTU\tWindow\tIRTT\n' >"$t/proc/net/route"
  printf 'eth0\t00000000\t0102A8C0\t0003\t0\t0\t100\t00000000\t0\t0\t0\n' >>"$t/proc/net/route"
  echo 0 >"$t/sys/class/net/eth0/statistics/rx_bytes"
  echo 0 >"$t/sys/class/net/eth0/statistics/tx_bytes"
  printf 'cpu  100 0 100 1000 0 0 0 0 0 0\ncpu0 100 0 100 1000 0 0 0 0 0 0\n' >"$t/proc/stat"

  # shellcheck disable=SC1090
  POWER_WATCH_PROC=$t/proc POWER_WATCH_SYS=$t/sys \
    POWER_PROFILE_GAMES_FILE=$t/watch/games \
    POWER_PROFILE_LOAD_FILE=$t/watch/load \
    source "$(command -v power-watch)"
  count_cpus
  load=$t/watch/load

  # disk <major> <minor> <name> <sectors read> <sectors written>: a
  # /proc/diskstats line.
  disk() {
    printf '%s %s %s 10 0 %s 5 10 0 %s 5 0 10 10 0 0 0 0 0 0\n' "$@"
  }
  # sample <uptime> <nvme0n1 sectors read> <written> [<sda read> <written>]
  # The partition, loop, zram and device-mapper lines move as much as
  # nvme0n1; none of them may count.
  sample() {
    printf '%s 100.00\n' "$1" >"$t/proc/uptime"
    {
      disk 259 0 nvme0n1 "$2" "$3"
      disk 259 1 nvme0n1p1 "$2" "$3"
      if [ $# -gt 3 ]; then
        disk 8 0 sda "$4" "$5"
        disk 8 1 sda1 "$4" "$5"
      fi
      disk 7 0 loop0 "$2" "$3"
      disk 252 0 zram0 "$2" "$3"
      disk 254 0 dm-0 "$2" "$3"
    } >"$t/proc/diskstats"
    load_sample
  }
  # expect <key>=<value>...: every pair is in the load file.
  expect() {
    local kv
    for kv in "$@"; do
      grep -qxF -- "$kv" "$load" || fail "load file has no $kv: $(cat "$load")"
    done
  }

  sample 1000.00 0 0 0 0
  [ ! -e "$load" ] || fail "one sample wrote the load file"
  # 10 s: nvme0n1 reads 40960 sectors (20 MiB) and writes 20480, sda writes
  # 81920.
  sample 1010.00 40960 20480 0 81920
  expect span=10 read_kib=2048 write_kib=5120 disk_kib=7168 disks=nvme0n1,sda \
    net_kib=0 iface=eth0 cores_centi=0
  pass "disk rate of whole physical disks only (no partitions, loop, zram, dm)"

  # The USB drive is unplugged: the window restarts, so its counters
  # leaving the sum is not read as a rate.
  rm -r "$t/sys/block/sda"
  sample 1015.00 40960 20480
  expect disks=nvme0n1,sda
  sample 1020.00 40960 30720
  expect span=5 read_kib=0 write_kib=1024 disk_kib=1024 disks=nvme0n1
  pass "window restarts when a disk goes away"

  # A counter goes back (disk re-created under the same name).
  sample 1025.00 40960 100
  expect span=5 write_kib=1024
  sample 1030.00 40960 5220
  expect span=5 read_kib=0 write_kib=512 disk_kib=512
  pass "window restarts when a disk counter goes back"

  rm "$t/sys/block/nvme0n1/device"
  sample 1035.00 40960 5220
  sample 1040.00 40960 5220
  expect span=5 disk_kib=0 disks=none
  pass "no physical disk: 0 KiB/s on none"
)

# --- can-sleep ---------------------------------------------------------------

fake=$t/bin
mkdir -p "$fake"
export FAKE=$t/fake
mkdir -p "$FAKE/bus"

# fake_bin <name>: a script on PATH whose body is stdin.
fake_bin() {
  {
    echo "#!$(command -v bash)"
    cat
  } >"$fake/$1"
  chmod +x "$fake/$1"
}

# DigiKam's PIDs are $FAKE/digikam.pids (none: not running).
fake_bin pgrep <<'EOF'
printf '%s\n' "$*" >>"$FAKE/pgrep.calls"
if [ -e "$FAKE/pgrep.fail" ]; then
  echo "pgrep: broken" >&2
  exit 3
fi
[ -s "$FAKE/digikam.pids" ] || exit 1
cat "$FAKE/digikam.pids"
EOF

# The session bus is $FAKE/bus: list (busctl list --unique),
# introspect-<conn> (Introspect reply of /digikam), actions-<conn>-<window>
# (actions() reply). A missing file is a failed call; $FAKE/bus.hang makes
# session calls hang.
fake_bin busctl <<'EOF'
printf '%s\n' "$*" >>"$FAKE/busctl.calls"
if [ "$1" = --user ] && [ -e "$FAKE/bus.hang" ]; then
  exec sleep 30 </dev/null >/dev/null
fi
case $* in
  "get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager BlockInhibited")
    echo 's ""'
    ;;
  "--user --json=short list --unique") exec cat "$FAKE/bus/list" ;;
  "--user --json=short call "*" /digikam org.freedesktop.DBus.Introspectable Introspect")
    exec cat "$FAKE/bus/introspect-$4"
    ;;
  "--user --json=short call "*" /digikam/"*" org.kde.KMainWindow actions")
    exec cat "$FAKE/bus/actions-$4-${5#/digikam/}"
    ;;
  *)
    echo "fake busctl: unexpected call: $*" >&2
    exit 2
    ;;
esac
EOF

fake_bin logger <<'EOF'
printf '%s\n' "$*" >>"$FAKE/log"
EOF

fake_bin systemctl <<'EOF'
printf '%s\n' "$*" >>"$FAKE/systemctl.calls"
case $1 in is-active) exit 3 ;; esac
exit 0
EOF

export PATH=$fake:$PATH
export XDG_RUNTIME_DIR=$t/run
mkdir -p "$XDG_RUNTIME_DIR"
export POWER_PROFILE_STATE_FILE=$t/state/state
export POWER_PROFILE_RUN_DIR=$t/applied
export POWER_PROFILE_LOAD_FILE=$t/load
export POWER_PROFILE_IDLE=1

# load_file <disk KiB/s|-> [<age s>]: power-watch's load file, without disk
# data for "-".
load_file() {
  {
    printf 'time=%s\nspan=60\ncores=0.10\ncores_centi=10\n' $((EPOCHSECONDS - ${2:-0}))
    printf 'net_kib=1\nrx_kib=1\ntx_kib=0\niface=eth0\n'
    if [ "$1" != - ]; then
      printf 'disk_kib=%s\nread_kib=%s\nwrite_kib=%s\ndisks=nvme0n1,sda\n' \
        "$1" $(($1 / 2)) $(($1 - $1 / 2))
    fi
  } >"$POWER_PROFILE_LOAD_FILE"
}

# explain: runs `can-sleep --explain` into out and rc.
explain() {
  rc=0
  out=$(power-profile can-sleep --explain 2>&1) || rc=$?
}
# has <line>...: every line is in out.
has() {
  local line
  for line in "$@"; do
    grep -qxF -- "$line" <<<"$out" || fail "no line '$line' in:"$'\n'"$out"
  done
}
# verdict <rc> <last line>
verdict() {
  [ "$rc" = "$1" ] || fail "exit $rc, expected $1:"$'\n'"$out"
  [ "$(tail -n 1 <<<"$out")" = "$2" ] || fail "last line is not '$2':"$'\n'"$out"
}

# windows <conn> <name>...: the Introspect reply of /digikam on <conn>, as
# Qt writes it, listing DigiKam's windows.
windows() {
  local conn=$1 name xml
  shift
  xml='<!DOCTYPE node PUBLIC "-//freedesktop//DTD D-BUS Object Introspection 1.0//EN"
"http://www.freedesktop.org/standards/dbus/1.0/introspect.dtd">
<node>
  <interface name="org.freedesktop.DBus.Introspectable">
    <method name="Introspect">
      <arg name="xml_data" type="s" direction="out"/>
    </method>
  </interface>
'
  for name in "$@"; do
    xml+="  <node name=\"$name\"/>"$'\n'
  done
  xml+='</node>'
  jq -cn --arg xml "$xml" '{type: "s", data: [$xml]}' >"$FAKE/bus/introspect-$conn"
}

# DigiKam with its main window on :1.7; :1.9 (PID 42420) and :1.3 are other
# programs, and a PID that is a prefix of DigiKam's must not match.
digikam_main() {
  echo 4242 >"$FAKE/digikam.pids"
  cat >"$FAKE/bus/list" <<'EOF'
[{"name":":1.3","pid":100,"process":"kded6"},{"name":":1.7","pid":4242,"process":".digikam-wrappe"},{"name":":1.9","pid":42420,"process":"other"},{"name":":1.12","pid":null,"process":null}]
EOF
  windows :1.7 Digikam
  echo '{"type":"as","data":[["file_quit","album_new","import_folder"]]}' \
    >"$FAKE/bus/actions-:1.7-Digikam"
}
# ... plus the Import window.
digikam_import() {
  digikam_main
  windows :1.7 Digikam MainWindow_1
  echo '{"type":"as","data":[["importui_close","importui_capture","file_quit"]]}' \
    >"$FAKE/bus/actions-:1.7-MainWindow_1"
}
reset_fakes() {
  rm -rf "$FAKE"
  mkdir -p "$FAKE/bus"
  rm -rf "$XDG_RUNTIME_DIR/power-profile"
}

idle_lines=(
  "stay-awake: ok (off)"
  "game: ok (none)"
  "cpu: ok (0.10 cores over 60 s)"
  "network: ok (1 KiB/s on eth0 (rx 1, tx 0))"
)

# An idle desktop: nothing copying, DigiKam not running.
reset_fakes
load_file 12
explain
has "${idle_lines[@]}" "disk: ok (12 KiB/s on nvme0n1,sda (read 6, write 6))" \
  "digikam: ok (not running)"
verdict 0 "=> may sleep"
[ "$(cat "$FAKE/pgrep.calls")" = "-u $UID -x -- digikam|\\.digikam-wrappe" ] ||
  fail "pgrep was asked: $(cat "$FAKE/pgrep.calls")"
[ ! -e "$FAKE/busctl.calls" ] || ! grep -q -- --user "$FAKE/busctl.calls" ||
  fail "the bus was asked while DigiKam is not running"
pass "idle desktop: disk ok, DigiKam not running, may sleep"

# DigiKam's main window only.
reset_fakes
load_file 12
digikam_main
explain
has "digikam: ok (no Import window)"
verdict 0 "=> may sleep"
! grep -q ':1\.9\|:1\.3' "$FAKE/busctl.calls" || fail "asked another program's connection"
[ "$(grep -c -- --user "$FAKE/busctl.calls")" = 3 ] ||
  fail "expected 3 bus calls (list, Introspect, actions):"$'\n'"$(cat "$FAKE/busctl.calls")"
pass "DigiKam main window only: ok"

# The Import window, open (copying, on a prompt or idle: all the same).
reset_fakes
load_file 12
digikam_import
explain
has "${idle_lines[@]}" "disk: ok (12 KiB/s on nvme0n1,sda (read 6, write 6))" \
  "digikam: BUSY (Import window open)"
verdict 1 "=> busy: digikam: Import window open"
pass "Import window open: busy"

# hypridle's call: busy, logged once per change.
rc=0
out=$(power-profile can-sleep) || rc=$?
[ "$rc" = 1 ] && [ "$out" = "busy: digikam: Import window open" ] ||
  fail "can-sleep: exit $rc, $out"
power-profile can-sleep >/dev/null || true
[ "$(cat "$FAKE/log")" = "-t power-profile -- can-sleep: busy: digikam: Import window open" ] ||
  fail "journal got: $(cat "$FAKE/log")"
pass "Import window: logged once as can-sleep: busy"

# Suspend now ignores it.
power-profile suspend --now
grep -qxF -- "--no-ask-password suspend -i" "$FAKE/systemctl.calls" ||
  fail "suspend --now did not suspend: $(cat "$FAKE/systemctl.calls")"
pass "Suspend now suspends during an import"

# The Import window closes: may sleep again, logged.
digikam_main
rc=0
out=$(power-profile can-sleep) || rc=$?
[ "$rc" = 0 ] || fail "can-sleep after the Import window closed: exit $rc, $out"
[ "$(tail -n 1 "$FAKE/log")" = "-t power-profile -- can-sleep: may sleep" ] ||
  fail "journal got: $(cat "$FAKE/log")"
pass "Import window closed: may sleep"

# No answer: the window list, a window's actions(), the bus, or DigiKam
# not on the bus at all.
no_answer="digikam: BUSY (DigiKam runs, no answer over D-Bus)"
reset_fakes
load_file 12
digikam_import
rm "$FAKE/bus/introspect-:1.7"
explain
has "$no_answer"
verdict 1 "=> busy: digikam: DigiKam runs, no answer over D-Bus"
pass "no window list: busy"

reset_fakes
load_file 12
digikam_main
windows :1.7 Digikam MainWindow_1
explain
has "$no_answer"
pass "a window without actions(): busy"

reset_fakes
load_file 12
digikam_main
rm "$FAKE/bus/list"
explain
has "$no_answer"
pass "busctl list fails: busy"

reset_fakes
load_file 12
digikam_main
echo 777 >"$FAKE/digikam.pids"
explain
has "$no_answer"
pass "DigiKam not on the session bus: busy"

reset_fakes
load_file 12
digikam_main
touch "$FAKE/bus.hang"
start=$SECONDS
explain
has "$no_answer"
[ $((SECONDS - start)) -lt 10 ] || fail "a hung bus held can-sleep $((SECONDS - start)) s"
pass "hung bus: busy within the timeout"

# A second connection of DigiKam's that does not answer does not matter
# when the one with its windows answered.
reset_fakes
load_file 12
digikam_main
echo $'4242\n4243' >"$FAKE/digikam.pids"
sed -i 's/^\[/[{"name":":1.8","pid":4243,"process":".digikam-wrappe"},/' "$FAKE/bus/list"
explain
has "digikam: ok (no Import window)"
pass "a second, silent connection next to the windows' one: ok"

reset_fakes
load_file 12
touch "$FAKE/pgrep.fail"
explain
has "digikam: BUSY (pgrep failed: pgrep: broken)"
pass "pgrep fails: busy"

# --- disk ----------------------------------------------------------------------

reset_fakes
load_file 50000
explain
has "${idle_lines[@]}" \
  "disk: BUSY (50000 KiB/s on nvme0n1,sda (read 25000, write 25000) over 60 s, busy at 1024)" \
  "digikam: ok (not running)"
verdict 1 "=> busy: disk: 50000 KiB/s on nvme0n1,sda (read 25000, write 25000) over 60 s, busy at 1024"
rc=0
out=$(power-profile can-sleep) || rc=$?
[ "$rc" = 1 ] || fail "can-sleep during a copy: exit $rc, $out"
[ "$(cat "$FAKE/log")" = "-t power-profile -- can-sleep: busy: disk: 50000 KiB/s on nvme0n1,sda (read 25000, write 25000) over 60 s, busy at 1024" ] ||
  fail "journal got: $(cat "$FAKE/log")"
pass "a copy: disk busy with its rate, logged"

load_file 1023
explain
has "disk: ok (1023 KiB/s on nvme0n1,sda (read 511, write 512))"
verdict 0 "=> may sleep"
load_file 1024
explain
verdict 1 "=> busy: disk: 1024 KiB/s on nvme0n1,sda (read 512, write 512) over 60 s, busy at 1024"
load_file 50000
export POWER_PROFILE_BUSY_DISK_KIBPS=100000
explain
unset POWER_PROFILE_BUSY_DISK_KIBPS
has "disk: ok (50000 KiB/s on nvme0n1,sda (read 25000, write 25000))"
pass "busy from 1024 KiB/s (the option moves it)"

# No disk data: busy, whatever the reason.
load_file -
explain
has "cpu: ok (0.10 cores over 60 s)" \
  "disk: BUSY (no disk data from power-watch (systemctl --user restart power-watch))"
verdict 1 "=> busy: disk: no disk data from power-watch (systemctl --user restart power-watch)"
load_file 12
sed -i 's/^disk_kib=.*/disk_kib=lots/' "$POWER_PROFILE_LOAD_FILE"
explain
has "disk: BUSY (no disk data from power-watch (systemctl --user restart power-watch))"
load_file 12 100
explain
has "disk: BUSY (load data 100 s old (systemctl --user status power-watch))"
rm "$POWER_PROFILE_LOAD_FILE"
explain
has "load: BUSY (no load data from power-watch (systemctl --user status power-watch))" \
  "disk: BUSY (no load data from power-watch (systemctl --user status power-watch))"
verdict 1 "=> busy: load: no load data from power-watch (systemctl --user status power-watch); disk: no load data from power-watch (systemctl --user status power-watch)"
pass "no, stale or unreadable disk data: busy"

echo "all power-profile checks passed"

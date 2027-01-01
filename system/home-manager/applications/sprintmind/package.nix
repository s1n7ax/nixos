/**
  sprintmind: opens the Sprintmind app and drives its tailnet connection
  (see sprintmind.sh). The tools are arguments so the flake check can swap
  tailscale, Chrome, notify-send and xdg-open for fakes.
*/
{
  lib,
  writeShellApplication,
  coreutils,
  gnused,
  jq,
  procps,
  util-linux,
  libnotify,
  xdg-utils,
  tailscale,
  google-chrome,
  url,
  hostname,
  proxyPort,
  connectTimeout ? 15,
  barSignal ? 8,
}:
writeShellApplication {
  name = "sprintmind";
  runtimeInputs = [
    coreutils
    gnused
    jq
    procps
    util-linux
    libnotify
    xdg-utils
    tailscale
    google-chrome
  ];
  text = ''
    export SPRINTMIND_URL=${lib.escapeShellArg url}
    export SPRINTMIND_PROXY=socks5://127.0.0.1:${toString proxyPort}
    export SPRINTMIND_HOSTNAME=${lib.escapeShellArg hostname}
    export SPRINTMIND_CONNECT_TIMEOUT=${toString connectTimeout}
    export SPRINTMIND_BAR_SIGNAL=${toString barSignal}
  ''
  + builtins.readFile ./sprintmind.sh;
}

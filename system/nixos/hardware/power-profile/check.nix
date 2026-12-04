/**
  Flake check: runs the busy check (`power-profile can-sleep`) and
  power-watch's disk sampling against fake data (see test.sh). Building
  both scripts with writeShellApplication shellchecks them.
*/
{
  runCommand,
  writeShellApplication,
  coreutils,
  gnused,
  jq,
  shellcheck,
}:
let
  # pgrep, busctl, logger and systemctl come from test.sh's fakes.
  cli = writeShellApplication {
    name = "power-profile";
    runtimeInputs = [
      coreutils
      jq
    ];
    text = builtins.readFile ./power-profile.sh;
  };
  watch = writeShellApplication {
    name = "power-watch";
    runtimeInputs = [
      coreutils
      gnused
    ];
    text = builtins.readFile ./power-watch.sh;
  };
in
runCommand "power-profile-check"
  {
    nativeBuildInputs = [
      cli
      watch
      gnused
      jq
      shellcheck
    ];
  }
  ''
    shellcheck -s bash ${./test.sh}
    bash ${./test.sh}
    touch $out
  ''

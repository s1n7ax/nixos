# Flake check: runs the real hub and agent, and Caddy with the real Caddyfile,
# against a fake Podman socket and fake drives in the sandbox (see test.py).
{
  runCommand,
  callPackage,
  writeShellScriptBin,
  caddy,
  python3,
  sqlite,
}:
let
  scripts = callPackage ./scripts.nix {
    # `findmnt` that finds the mount points listed in $FAKE_MOUNTS.
    util-linux = writeShellScriptBin "findmnt" ''
      [[ " $* " == *" --types noautofs "* ]] || exit 2
      grep -qxF -- "''${@: -1}" "$FAKE_MOUNTS"
    '';
  };
in
runCommand "beszel-check"
  {
    nativeBuildInputs = [
      scripts.beszel
      scripts.hub-prepare
      scripts.agent-run
      caddy
      python3
      sqlite
    ];
  }
  ''
    export HOME=$PWD/home
    printf '{\nauto_https off\nadmin off\n}\n:8090 {\n%s\n}\n' "$(<${./Caddyfile})" >Caddyfile
    python3 ${./test.py} "$PWD/Caddyfile"
    touch $out
  ''

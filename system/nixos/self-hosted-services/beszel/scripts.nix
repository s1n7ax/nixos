{
  writeShellApplication,
  callPackage,
  coreutils,
  openssh,
  openssl,
  sqlite,
  util-linux,
}:
let
  beszel = callPackage ./package.nix { };
in
{
  inherit beszel;

  hub-prepare = writeShellApplication {
    name = "beszel-hub-prepare";
    runtimeInputs = [
      beszel
      coreutils
      openssh
      openssl
      sqlite
    ];
    text = builtins.readFile ./hub-prepare.sh;
  };

  agent-run = writeShellApplication {
    name = "beszel-agent-run";
    runtimeInputs = [
      beszel
      coreutils
      util-linux
    ];
    text = builtins.readFile ./agent.sh;
  };
}

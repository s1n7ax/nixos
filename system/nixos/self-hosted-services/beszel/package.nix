{
  lib,
  stdenvNoCC,
  fetchurl,
}:
# Beszel's official release binaries: 0.22.0 is the first version that lists
# stopped containers, and nixpkgs is older. Drop this for pkgs.beszel once
# nixpkgs has 0.22.0 or later.
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "beszel";
  version = "0.22.0";

  srcs = [
    (fetchurl {
      url = "https://github.com/henrygd/beszel/releases/download/v${finalAttrs.version}/beszel_linux_amd64.tar.gz";
      hash = "sha256-XThaWOihUIiTSt3aZdZrqYM/19D7WK+Wcc1gvCRDmlw=";
    })
    (fetchurl {
      url = "https://github.com/henrygd/beszel/releases/download/v${finalAttrs.version}/beszel-agent_linux_amd64.tar.gz";
      hash = "sha256-89z316vYrHzcodYCXsACCeO4do+HGCgDwhaDTnjk8LQ=";
    })
  ];
  sourceRoot = ".";

  # The names services.beszel expects.
  installPhase = ''
    runHook preInstall
    install -Dm755 beszel $out/bin/beszel-hub
    install -Dm755 beszel-agent $out/bin/beszel-agent
    runHook postInstall
  '';

  meta = {
    description = "Lightweight server monitoring hub and agent";
    homepage = "https://github.com/henrygd/beszel";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
})

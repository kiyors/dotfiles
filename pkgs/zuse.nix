{
  lib,
  stdenv,
  fetchurl,
}:

let
  pname = "zuse";
  version = "0.28.6";

  sources = {
    "aarch64-darwin" = {
      url = "https://github.com/opcodehq/zuse/releases/download/v${version}/zuse-${version}-macos-aarch64.tar.gz";
      sha256 = "sha256-LHEZ2ypkqAp/6vMxdAk4h5d3ESrvNAZevmj8z7cNYsU=";
    };
    "x86_64-darwin" = {
      url = "https://github.com/opcodehq/zuse/releases/download/v${version}/zuse-${version}-macos-x86_64.tar.gz";
      sha256 = "sha256-Ztpp22Od17/RrcrPYs19NRP2/oHrhmeLP+k3+kkyQf0=";
    };
  };

  src = fetchurl {
    inherit
      (sources.${stdenv.hostPlatform.system}
        or (throw "Unsupported system: ${stdenv.hostPlatform.system}")
      )
      url
      sha256
      ;
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  # The app bundle ships signed and notarized; stripping would rewrite the
  # Mach-O binaries and invalidate that signature.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    # Keep the release archive's layout intact so its launchers can find
    # Zuse.app relative to themselves, then expose the pieces Nix expects.
    mkdir -p $out/Applications $out/bin $out/libexec/zuse
    cp -R Zuse.app $out/libexec/zuse/
    cp -R bin $out/libexec/zuse/

    ln -s ../libexec/zuse/Zuse.app $out/Applications/Zuse.app
    for launcher in zuse zuse-server zuse-relay; do
      ln -s ../libexec/zuse/bin/$launcher $out/bin/$launcher
    done

    runHook postInstall
  '';

  meta = with lib; {
    description = "Desktop workspace for coding agents, chats, and browser automation";
    homepage = "https://github.com/opcodehq/zuse";
    changelog = "https://github.com/opcodehq/zuse/releases/tag/v${version}";
    license = licenses.agpl3Only;
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
    mainProgram = "zuse";
    platforms = [
      "aarch64-darwin"
      "x86_64-darwin"
    ];
  };
}

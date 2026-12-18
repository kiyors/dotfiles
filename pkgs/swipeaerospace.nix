{
  lib,
  stdenv,
  fetchurl,
  unzip,
}:

let
  pname = "swipeaerospace";
  version = "0.5.3";

  src = fetchurl {
    url = "https://github.com/MediosZ/SwipeAeroSpace/releases/download/v${version}/SwipeAeroSpace.zip";
    hash = "sha256-XdTlgNIcNpNBDepVMiGkq3C8f+RdF1/pUeZVIGu7TOc=";
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  # The app bundle ships signed; stripping would rewrite the Mach-O binary and
  # invalidate its code signature.
  dontStrip = true;

  nativeBuildInputs = [ unzip ];

  sourceRoot = ".";

  unpackPhase = ''
    runHook preUnpack

    unzip -q "$src"
    find SwipeAeroSpace.app -name '._*' -delete

    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/Applications $out/bin
    cp -R SwipeAeroSpace.app $out/Applications/
    ln -s ../Applications/SwipeAeroSpace.app/Contents/MacOS/SwipeAeroSpace $out/bin/swipeaerospace

    runHook postInstall
  '';

  meta = with lib; {
    description = "Switch AeroSpace workspaces by swiping";
    homepage = "https://github.com/MediosZ/SwipeAeroSpace";
    changelog = "https://github.com/MediosZ/SwipeAeroSpace/releases/tag/v${version}";
    license = with licenses; [
      asl20
      mit
    ];
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
    mainProgram = "swipeaerospace";
    platforms = platforms.darwin;
  };
}

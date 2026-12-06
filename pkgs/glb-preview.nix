{
  lib,
  stdenv,
  fetchurl,
  unzip,
}:

let
  pname = "glb-preview";
  version = "1.0.0";

  src = fetchurl {
    url = "https://github.com/DeepARSDK/glb-preview/releases/download/v${version}/GLBPreview.zip";
    sha256 = "sha256-v+BIPVeQPaKan7N9FXfQ1yoSt3eiqBEFb3lNVMk+jOg=";
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  # The app bundle and embedded extensions ship ad-hoc signed; stripping would
  # rewrite the Mach-O binaries and invalidate their signatures.
  dontStrip = true;

  nativeBuildInputs = [ unzip ];

  sourceRoot = ".";

  unpackPhase = ''
    runHook preUnpack

    unzip -q "$src"
    # The release archive ships AppleDouble (._*) metadata files inside the
    # bundle, which break codesign resource verification.
    find GLBPreview.app -name '._*' -delete

    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/Applications
    cp -R GLBPreview.app $out/Applications/

    runHook postInstall
  '';

  meta = with lib; {
    description = "macOS Quick Look extension for previewing .glb (glTF Binary) files";
    homepage = "https://github.com/DeepARSDK/glb-preview";
    changelog = "https://github.com/DeepARSDK/glb-preview/releases/tag/v${version}";
    license = licenses.unfree;
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
    platforms = platforms.darwin;
  };
}

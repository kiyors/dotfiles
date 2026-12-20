{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:

let
  pname = "leaf";
  version = "1.29.4";

  sources = {
    "x86_64-linux" = {
      url = "https://github.com/RivoLink/leaf/releases/download/${version}/leaf-linux-x86_64";
      sha256 = "sha256-u2YVna2XkGHsJw3Gk//PRRKf53FDD00+ShgD7snh8qk=";
    };
    "aarch64-darwin" = {
      url = "https://github.com/RivoLink/leaf/releases/download/${version}/leaf-macos-arm64";
      sha256 = "sha256-zTa6M6p22gUFZcBL6Z2ViJToQszAsbgkjgGlORjtTXg=";
    };
  };

  src = fetchurl {
    inherit
      (sources.${stdenv.hostPlatform.system}
        or (throw "Unsupported system for leaf: ${stdenv.hostPlatform.system}")
      )
      url
      sha256
      ;
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  dontUnpack = true;
  dontStrip = true;

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    autoPatchelfHook
  ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/leaf"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Terminal Markdown previewer with a GUI-like experience";
    homepage = "https://leaf.rivolink.mg/";
    changelog = "https://github.com/RivoLink/leaf/blob/${version}/CHANGELOG.md";
    license = licenses.mit;
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
    mainProgram = "leaf";
    platforms = builtins.attrNames sources;
  };
}

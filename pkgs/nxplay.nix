{
  lib,
  stdenv,
  fetchurl,
  buildEnv,
  _7zz,
  makeBinaryWrapper,
  rcodesign,
  uv,
  zstd,
  glslang,
}:

let
  pname = "nxplay";
  version = "2.27.1";

  src = fetchurl {
    url = "https://github.com/varyform/nx-native-wrapper/releases/download/v${version}/NX-Play-${version}.dmg";
    hash = "sha256-slWBAQUjvsYYqmQ8M8+GW3ZUgegKgQmYz3Cipfr0XrQ=";
  };

  toolsEnv = buildEnv {
    name = "nxplay-tools";
    paths = [
      uv
      zstd
      glslang
    ];
    pathsToLink = [ "/bin" ];
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  # Preserve bundled tool signatures and allow explicit re-signing after
  # wrapping NX Play.app.
  dontStrip = true;
  dontPatchShebangs = true;

  nativeBuildInputs = [
    _7zz
    makeBinaryWrapper
    rcodesign
  ];

  sourceRoot = ".";

  unpackPhase = ''
    runHook preUnpack

    7zz x -bd "$src" >/dev/null
    find "NX Play.app" -name '._*' -delete

    runHook postUnpack
  '';

  installPhase = ''
      runHook preInstall

      mkdir -p $out/Applications $out/bin
      cp -R "NX Play.app" $out/Applications/

      # Check PATH for tools provided by Nix/nanobrew before falling back to
      # Homebrew's `brew bundle check --file Brewfile`.
      substituteInPlace "$out/Applications/NX Play.app/Contents/Resources/Setup/setup" \
        --replace-fail \
          'if brew bundle check --file Brewfile --no-upgrade > /dev/null 2>&1; then ok "Homebrew tools (Brewfile)"' \
          'if command -v uv >/dev/null && command -v xcodegen >/dev/null && command -v zstd >/dev/null && command -v glslangValidator >/dev/null; then ok "Tools (uv, xcodegen, zstd, glslang)"
    elif brew bundle check --file Brewfile --no-upgrade > /dev/null 2>&1; then ok "Homebrew tools (Brewfile)"'

      # GNU mktemp (from coreutils) requires explicit X's in `-t` templates.
      substituteInPlace "$out/Applications/NX Play.app/Contents/Resources/nxplay" \
        --replace-fail 'mktemp -t nxplay-ipa-t0' 'mktemp -t nxplay-ipa-t0.XXXXXX' \
        --replace-fail 'mktemp -t nxplay-ipa)' 'mktemp -t nxplay-ipa.XXXXXX)' \
        --replace-fail 'mktemp -t nxplay-macapp' 'mktemp -t nxplay-macapp.XXXXXX' \
        --replace-fail 'mktemp -t nxplay-xcode' 'mktemp -t nxplay-xcode.XXXXXX' \
        --replace-fail 'mktemp -t nxplay)' 'mktemp -t nxplay.XXXXXX)'

      # Wrap the app executable so Spotlight/Finder launches inherit Nix's
      # uv/zstd/glslang and nanobrew's xcodegen on PATH.
      wrapProgramBinary "$out/Applications/NX Play.app/Contents/MacOS/NX Play" \
        --prefix PATH : "${toolsEnv}/bin:/opt/nanobrew/prefix/bin"

      makeBinaryWrapper "$out/Applications/NX Play.app/Contents/Resources/nxplay" $out/bin/nxplay \
        --prefix PATH : "${toolsEnv}/bin:/opt/nanobrew/prefix/bin"

      runHook postInstall
  '';

  postFixup = ''
    rcodesign sign "$out/Applications/NX Play.app"
  '';

  meta = with lib; {
    description = "Mac app to build, play, install and manage Switch games with nxnative, on the Mac and on iPhone/iPad";
    homepage = "https://github.com/varyform/nx-native-wrapper";
    changelog = "https://github.com/varyform/nx-native-wrapper/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
    mainProgram = "nxplay";
    platforms = [
      "aarch64-darwin"
      "x86_64-darwin"
    ];
  };
}

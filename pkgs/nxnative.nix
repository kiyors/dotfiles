{
  lib,
  stdenv,
  fetchurl,
  buildEnv,
  _7zz,
  makeBinaryWrapper,
  rcodesign,
  python313,
  zstd,
  glslang,
}:

let
  pname = "nxnative";
  version = "1.0.202612200600";

  src = fetchurl {
    url = "https://github.com/seedds/nxnative/releases/download/gui-v${version}/NxNative-${version}.dmg";
    hash = "sha256-NgKFaMVdOe+jhEYDaK2dQSg6LMWmQTZhktvEcrSdMbw=";
  };

  pythonPkgs = python313.pkgs;

  zbic = pythonPkgs.buildPythonPackage rec {
    pname = "zbic";
    version = "1.0.1.post1";
    pyproject = true;

    src = pythonPkgs.fetchPypi {
      inherit pname version;
      hash = "sha256-p5jCSupY+BoLS7Aibw84O35/B6mgFQcyy0XcZaxUH/M=";
    };

    build-system = [ pythonPkgs.setuptools ];

    pythonImportsCheck = [ "zbic" ];

    meta = {
      description = "ZBIC compression algorithm of Nintendo Switch";
      homepage = "https://github.com/kinnay/zbic";
      license = lib.licenses.gpl2Only;
    };
  };

  nsz = pythonPkgs.buildPythonPackage rec {
    pname = "nsz";
    version = "5.0.0";
    pyproject = true;

    src = pythonPkgs.fetchPypi {
      inherit pname version;
      hash = "sha256-3K2gLoDwZyGmTE19vX10rlac22UCvmNPTqFv+wb6ies=";
    };

    build-system = [ pythonPkgs.setuptools ];

    dependencies = with pythonPkgs; [
      pycryptodome
      zstandard
      enlighten
    ];

    pythonImportsCheck = [ "nsz" ];

    meta = {
      description = "NSZ - Homebrew compatible NSP/XCI compressor/decompressor";
      homepage = "https://github.com/nicoboss/nsz";
      license = lib.licenses.mit;
    };
  };

  pythonEnv = python313.withPackages (
    ps: with ps; [
      lz4
      capstone
      fonttools
      backports-zstd
      nsz
      zbic
    ]
  );

  toolsEnv = buildEnv {
    name = "nxnative-tools";
    paths = [
      zstd
      glslang
    ];
    pathsToLink = [ "/bin" ];
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  # Preserve dmsh_chain.lock fingerprints on bundled native tools and allow
  # explicit re-signing after wrapping NxNative.app.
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
    find NxNative.app -name '._*' -delete

    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    # Expose a virtualenv layout so RepoLocator.autoDetectPython picks up Nix's
    # Python 3.13 + packages automatically via VIRTUAL_ENV.
    mkdir -p $out/libexec/venv/bin
    ln -s ${pythonEnv}/bin/python3.13 $out/libexec/venv/bin/python3
    ln -s ${pythonEnv}/lib $out/libexec/venv/lib
    cat > $out/libexec/venv/pyvenv.cfg <<EOF
    home = ${python313}/bin
    include-system-site-packages = true
    version = ${python313.version}
    EOF

    mkdir -p $out/Applications $out/bin $out/share/nxnative
    cp -R NxNative.app $out/Applications/
    tar -xzf $out/Applications/NxNative.app/Contents/Resources/nxnative-repo.tar.gz -C $out/share/nxnative

    # Wrap the app executable so Spotlight/Finder launches inherit VIRTUAL_ENV
    # (Nix Python) and PATH (Nix zstd/glslang + nanobrew xcodegen).
    wrapProgramBinary $out/Applications/NxNative.app/Contents/MacOS/NxNative \
      --set VIRTUAL_ENV "$out/libexec/venv" \
      --prefix PATH : "${toolsEnv}/bin:/opt/nanobrew/prefix/bin"

    ln -s ../Applications/NxNative.app/Contents/MacOS/NxNative $out/bin/nxnative

    makeBinaryWrapper $out/libexec/venv/bin/python3 $out/bin/nxnative-cli \
      --add-flags "$out/share/nxnative/scripts/build_ipa_from_nsp.py" \
      --prefix PATH : "${toolsEnv}/bin:/opt/nanobrew/prefix/bin"

    runHook postInstall
  '';

  postFixup = ''
    rcodesign sign "$out/Applications/NxNative.app"
  '';

  meta = with lib; {
    description = "Run Nintendo Switch and Switch 2 games natively on Apple silicon Macs, iPhone and iPad";
    homepage = "https://github.com/seedds/nxnative";
    changelog = "https://github.com/seedds/nxnative/releases/tag/gui-v${version}";
    license = licenses.mit;
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
    mainProgram = "nxnative";
    platforms = [ "aarch64-darwin" ];
  };
}

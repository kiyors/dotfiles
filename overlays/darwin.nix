# Disable failing/hanging checkPhase tests on Darwin.
final: prev:
let
  skipCheckDarwin = oldAttrs: {
    doCheck = if final.stdenv.hostPlatform.isDarwin then false else (oldAttrs.doCheck or true);
  };
in
{
  # https://github.com/NixOS/nixpkgs/issues/507531
  direnv = prev.direnv.overrideAttrs skipCheckDarwin;

  # SIGTRAP on Darwin
  afdko = prev.afdko.overrideAttrs skipCheckDarwin;

  # e2e_capture test failure on Darwin (issue #573527)
  atuin = prev.atuin.overrideAttrs skipCheckDarwin;

  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (_pythonFinal: pythonPrev: {
      # SIGTRAP on Darwin
      afdko = pythonPrev.afdko.overridePythonAttrs skipCheckDarwin;
    })
  ];
}

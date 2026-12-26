# Temporary workarounds for packages incompatible with Cargo 1.100's new target/ layout.
# Remove once nixpkgs updates these packages.
_final: prev: {
  # tests/integration_tests.rs pops twice from current_exe() assuming deps/.
  rustlings = prev.rustlings.overrideAttrs (oldAttrs: {
    patches = (oldAttrs.patches or [ ]) ++ [
      ./patches/rustlings-cargo-bin-exe.patch
    ];
  });

  # build.rs walks up 4 ancestors from OUT_DIR, landing in $releaseDir/assets
  # instead of $releaseDir/../assets.
  git-ignore = prev.git-ignore.overrideAttrs (_: {
    postInstall = ''
      assets=$releaseDir/assets
      installManPage $assets/git-ignore.1
      installShellCompletion $assets/git-ignore.{bash,fish} --zsh $assets/_git-ignore
    '';
  });
}

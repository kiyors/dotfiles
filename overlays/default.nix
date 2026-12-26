{ inputs, ... }:
{
  # Overlay custom derivations into nixpkgs so you can use pkgs.<name>
  additions = final: _prev: import ../pkgs { pkgs = final; };

  # https://wiki.nixos.org/wiki/Overlays
  modifications =
    final: prev:
    {
      # rayburst = (import ./rayburst.nix final prev).rayburst;
      # motrix-next = final.rayburst;

      stable = import inputs.nixpkgs-stable {
        system = final.stdenv.hostPlatform.system;
        config.allowUnfree = true;
      };

      # Fix sheldon build failure: cargo-setup-hook sets LIBGIT2_NO_VENDOR=1,
      # requiring libgit2 in buildInputs for pkg-config to probe it.
      sheldon = prev.sheldon.overrideAttrs (oldAttrs: {
        buildInputs = (oldAttrs.buildInputs or [ ]) ++ [ final.libgit2 ];
      });

      # Fix go-mockery checkPhase failure (incompatible export data format with newer Go)
      go-mockery = prev.go-mockery.overrideAttrs (_: {
        doCheck = false;
      });

      # Fix sesh build failure: mockery fails under Go 1.27, but sesh compiles without it
      sesh = prev.sesh.overrideAttrs (oldAttrs: {
        preBuild = "";
        doCheck = false;
        nativeBuildInputs = builtins.filter (x: (x.pname or "") != "go-mockery") (
          oldAttrs.nativeBuildInputs or [ ]
        );
      });
    }
    // import ./darwin.nix final prev
    // import ./cargo-1.100.nix final prev;
}

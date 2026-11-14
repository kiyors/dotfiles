{
  pkgs,
  inputs,
  config,
  lib,
  ...
}:
{
  imports = [ inputs.nix-homebrew.darwinModules.nix-homebrew ];

  inherit
    (lib.mkModule {
      globalConfig = config;
      name = "darwin.homebrew";
      description = "macOS Homebrew package manager setup";
      config = {
        environment = {
          systemPackages = with pkgs; [ pkg-config ];
          systemPath = [ "/opt/homebrew/bin" ];
          pathsToLink = [ "/Applications" ];
          variables = {
            HOMEBREW_PREFIX = "/opt/homebrew";
            HOMEBREW_CELLAR = "/opt/homebrew/Cellar";
            HOMEBREW_REPOSITORY = "/opt/homebrew";
            HOMEBREW_NO_INSTALL_FROM_API = "0";
            HOMEBREW_INSTALL_FROM_API = "1";
          };
        };
        nix-homebrew = {
          enable = true;
          user = "gaurav";
          enableRosetta = true;
          autoMigrate = false;
          mutableTaps = false;
          extraEnv = {
            HOMEBREW_VERSION = config.nix-homebrew.package.version;
          };
          taps = {
            "homebrew/homebrew-core" = inputs.homebrew-core;
            "homebrew/homebrew-cask" = inputs.homebrew-cask;
            "mhaeuser/homebrew-mhaeuser" = inputs.homebrew-mhaeuser;
            "netbirdio/homebrew-tap" = inputs.homebrew-netbirdio;
            "Arthur-Ficial/homebrew-tap" = inputs.homebrew-arthur-ficial;
            "augani/homebrew-dory" = inputs.homebrew-augani;
            "abue-ammar/homebrew-tinycast" = inputs.homebrew-tinycast;
            "crmne/homebrew-tap" = inputs.homebrew-crmne;
            "anomalyco/homebrew-tap" = inputs.homebrew-anomalyco;
          };
        };

        # Activation scripts run as root, allowing native path manipulation
        system.activationScripts.preActivation.text = ''
          echo "━━━ Checking Prerequisites ━━━"

          # Check and install Xcode Command Line Tools
          if ! xcode-select -p &> /dev/null; then
            echo "Installing Xcode Command Line Tools..."
            touch /tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
            PROD=$(softwareupdate -l | grep "\*.*Command Line" | tail -n 1 | sed 's/^[^C]* //')
            if [ -n "$PROD" ]; then
              softwareupdate -i "$PROD" --verbose
              echo "✓ Xcode Command Line Tools: Installed"
            else
              echo "⚠️  Could not auto-install. Run manually: xcode-select --install"
            fi
            rm -f /tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
          else
            echo "✓ Xcode Command Line Tools: $(xcode-select -p)"
          fi

          # Check and install Rosetta 2
          if /usr/bin/pgrep -q oahd; then
            echo "✓ Rosetta 2: Installed"
          else
            echo "Installing Rosetta 2..."
            if /usr/sbin/softwareupdate --install-rosetta --agree-to-license 2>/dev/null; then
              echo "✓ Rosetta 2: Installed successfully"
            else
              echo "⚠️  Rosetta 2 installation failed. Run manually:"
              echo "   sudo softwareupdate --install-rosetta --agree-to-license"
            fi
          fi

          # Configure full Xcode path if it has finished downloading via Homebrew mas
          if [ -d "/Applications/Xcode.app" ]; then
            echo "Configuring Xcode developer directory..."
            xcode-select --switch /Applications/Xcode.app/Contents/Developer
            xcodebuild -license accept || true

            # Install Xcode system components (CoreSimulator.framework, etc.) when
            # first launch is pending. Without these, xcodebuild cannot load
            # IDESimulatorFoundation and every xcodebuild invocation spews
            # "Library not loaded: /Library/Developer/PrivateFrameworks/CoreSimulator.framework".
            if ! xcodebuild -checkFirstLaunchStatus &>/dev/null; then
              echo "Running Xcode first launch (installing system components)..."
              xcodebuild -runFirstLaunch || true
              if xcodebuild -checkFirstLaunchStatus &>/dev/null; then
                echo "✓ Xcode system components: installed"
              else
                echo "⚠️  Xcode first launch incomplete. Run manually: sudo xcodebuild -runFirstLaunch"
              fi
            else
              echo "✓ Xcode system components: up-to-date"
            fi

            # ⬇️ ADD THIS LINE HERE ⬇️
            echo "Ensuring Metal Toolchain component is installed..."
            xcodebuild -downloadComponent MetalToolchain || true

            # Optional: Uncomment this to keep Xcode footprint minimal (~20GB savings)
            # echo "Purging unneeded simulation runtimes..."
            # rm -rf /Library/Developer/CoreSimulator/Profiles/Runtimes/*
          else
            echo "ℹ️  Xcode.app not found yet. It will be configured on the next switch after Homebrew finishes downloading it."
          fi

          # Trust non-official taps for casks
          if [ -x /opt/homebrew/bin/brew ]; then
            sudo -u gaurav /opt/homebrew/bin/brew trust abue-ammar/tinycast anomalyco/tap arthur-ficial/tap augani/dory crmne/tap mhaeuser/mhaeuser netbirdio/tap 2>/dev/null || true
          fi
        '';

        homebrew = {
          enable = true;
          global.brewfile = true;
          onActivation = {
            autoUpdate = false;
            cleanup = "uninstall";
            extraFlags = [ "--force" ];
            upgrade = true;
          };
          taps = builtins.attrNames config.nix-homebrew.taps;
          casks = [
            "iina"
            "blip"
            # "bruno"
            "ghostty"
            # "steam"
            # "raycast"
            "chatgpt"
            "vorssaint"
            "t3-code"
            "spotify"
            # "crmne/tap/spotifast"
            "wispr-flow"
            # "anomalyco/tap/hex"
            # "orbstack"
            # "robbietilton-compositor"
            "obsidian"
            # "gcloud-cli"
            "antigravity"
            # "antigravity-ide"
            "antigravity-cli"
            "google-gemini"
            "codex"
            "claude-code"
            # "google-drive"
            # "epic-games"
            "google-chrome"
            # "brave-browser"
            # "helium-browser"
            # "keyboardcleantool"
            # "Augani/dory/dory"
            # "abue-ammar/tinycast/tinycast"
            # "netbirdio/tap/netbird-ui"
            # "mhaeuser/mhaeuser/battery-toolkit"
          ];
          brews = [
            "mas"
            "mole"
            "bun"
            "sqlc"
            # "sheets"
            "opencode"
            # "colima"
            "docker"
            # "ollama"
            "libiconv"
            "container"
            "tesseract"
            "tesseract-lang"
            # "gemini-cli"
            "tree-sitter"
            "docker-buildx"
            # "tesseract-lang"
            "docker-compose"
            "docker-credential-helper"
            "tree-sitter-cli"
            # "netbirdio/tap/netbird"
            # "Arthur-Ficial/tap/apfel"
          ];

          # This declarative block takes over App Store duties perfectly
          masApps = {
            "WhatsApp Messenger" = 310633997;
            "Xcode" = 497799835;
            "apple developer" = 640199958;
            "TestFlight" = 899247664;
          };
        };
      };
    })
    options
    config
    ;
}

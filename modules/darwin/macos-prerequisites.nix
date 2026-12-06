# Xcode Command Line Tools, Rosetta 2 and Xcode setup, needed by both
# package backends. Runs whenever homebrew or nanobrew is enabled.
{ config, lib, ... }:
let
  cfg = config.modules.darwin;
in
{
  config = lib.mkIf (cfg.homebrew.enable || cfg.nanobrew.enable) {
    # Activation scripts run as root.
    system.activationScripts.preActivation.text = lib.mkBefore ''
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
        if [ "$(xcode-select -p 2>/dev/null)" != "/Applications/Xcode.app/Contents/Developer" ]; then
          echo "Configuring Xcode developer directory..."
          xcode-select --switch /Applications/Xcode.app/Contents/Developer
        fi

        # Install Xcode system components (CoreSimulator.framework, etc.) when
        # first launch is pending. Without these, xcodebuild cannot load
        # IDESimulatorFoundation and every xcodebuild invocation spews
        # "Library not loaded: /Library/Developer/PrivateFrameworks/CoreSimulator.framework".
        if ! xcodebuild -checkFirstLaunchStatus &>/dev/null; then
          echo "Running Xcode first launch (accepting license & installing system components)..."
          xcodebuild -license accept || true
          xcodebuild -runFirstLaunch || true
          if xcodebuild -checkFirstLaunchStatus &>/dev/null; then
            echo "✓ Xcode system components: installed"
          else
            echo "⚠️  Xcode first launch incomplete. Run manually: sudo xcodebuild -runFirstLaunch"
          fi
        else
          echo "✓ Xcode system components: up-to-date"
        fi

        if ! xcrun -f metal &>/dev/null; then
          echo "Installing Metal Toolchain component..."
          xcodebuild -downloadComponent MetalToolchain || true
        else
          echo "✓ Metal Toolchain: installed"
        fi

        # Optional: Uncomment this to keep Xcode footprint minimal (~20GB savings)
        # echo "Purging unneeded simulation runtimes..."
        # rm -rf /Library/Developer/CoreSimulator/Profiles/Runtimes/*
      else
        echo "ℹ️  Xcode.app not found yet. It will be configured on the next switch after Homebrew finishes downloading it."
      fi
    '';
  };
}

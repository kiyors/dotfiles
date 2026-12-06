{
  self,
  pkgs,
  config,
  lib,
  ...
}:
lib.mkModule {
  globalConfig = config;
  name = "darwin.settings";
  description = "macOS system defaults and UI settings";
  config = {
    programs.zsh = {
      enable = true;
      promptInit = "";
    };
    security.pam.services.sudo_local = {
      touchIdAuth = true;
      reattach = true;
    };
    power.restartAfterFreeze = true;

    # Raise launchd's default 256 soft file-descriptor limit for Rust/Node/Zed
    launchd.daemons."limit-maxfiles" = {
      serviceConfig = {
        ProgramArguments = [
          "/bin/launchctl"
          "limit"
          "maxfiles"
          "65536"
          "524288"
        ];
        RunAtLoad = true;
      };
    };

    services.jankyborders = {
      enable = true;
      style = "round";
      width = 4.0;
      hidpi = true;
      active_color = "0xffe1e3e4";
      inactive_color = "0xff494d64";
    };

    system = {
      configurationRevision = self.rev or self.dirtyRev or null;
      keyboard = {
        enableKeyMapping = true;
        remapCapsLockToEscape = true;
      };
      startup.chime = false;
      defaults = {
        loginwindow = {
          GuestEnabled = false;
          DisableConsoleAccess = true;
        };
        screencapture = {
          location = "~/Pictures/screenshots";
          target = "file";
          type = "png";
          disable-shadow = true;
        };
        finder = {
          NewWindowTarget = "Home";
          AppleShowAllFiles = true;
          AppleShowAllExtensions = true;
          _FXShowPosixPathInTitle = true;
          FXDefaultSearchScope = "SCcf";
          FXEnableExtensionChangeWarning = false;
          FXRemoveOldTrashItems = true;
          ShowPathbar = true;
          ShowStatusBar = true;
          CreateDesktop = false;
          QuitMenuItem = true;
          ShowExternalHardDrivesOnDesktop = false;
        };
        NSGlobalDomain = {
          NSAutomaticSpellingCorrectionEnabled = true;
          NSAutomaticCapitalizationEnabled = true;
          NSAutomaticPeriodSubstitutionEnabled = false;
          NSAutomaticWindowAnimationsEnabled = false;
          NSWindowShouldDragOnGesture = true;
          NSDocumentSaveNewDocumentsToCloud = false;
          "com.apple.trackpad.scaling" = 3.0;
          AppleShowAllExtensions = true;
          ApplePressAndHoldEnabled = false;
          InitialKeyRepeat = 15;
          KeyRepeat = 2;
        };
        dock = {
          orientation = "bottom";
          autohide = true;
          autohide-delay = 0.0;
          show-recents = false;
          mru-spaces = false;
          expose-group-apps = true;
          expose-animation-duration = 0.12;
          show-process-indicators = true;
          tilesize = 32;
          autohide-time-modifier = 0.15;
          magnification = true;
          largesize = 48;
          wvous-tl-corner = 1;
          wvous-tr-corner = 1;
          wvous-bl-corner = 1;
          wvous-br-corner = 1;
          persistent-apps = [
            "/System/Applications/Apps.app"
            "/Applications/Spotify.app"
            "/Applications/Ghostty.app"
            "/Applications/Google Chrome.app"
            "/Applications/WhatsApp.app"
            "/Applications/Obsidian.app"
          ];
        };
        WindowManager = {
          EnableStandardClickToShowDesktop = false;
          GloballyEnabled = false;
        };
        trackpad = {
          Clicking = true;
          TrackpadRightClick = true;
          TrackpadThreeFingerDrag = true;
        };
        SoftwareUpdate.AutomaticallyInstallMacOSUpdates = false;
        menuExtraClock = {
          Show24Hour = false;
          ShowAMPM = true;
          ShowDate = 1;
          ShowDayOfWeek = true;
        };
        controlcenter = {
          BatteryShowPercentage = true;
          Bluetooth = true;
          FocusModes = true;
          AirDrop = true;
          Display = false;
          Sound = false;
          NowPlaying = false;
        };
        CustomUserPreferences = {
          "com.apple.desktopservices" = {
            DSDontWriteNetworkStores = true;
            DSDontWriteUSBStores = true;
          };
          "com.apple.CrashReporter" = {
            DialogType = "none";
          };
          "com.apple.AdLib" = {
            allowApplePersonalizedAdvertising = false;
          };
          "com.apple.Siri" = {
            StatusMenuVisible = false;
          };
        };
      };
      # Declarative default app associations (runs per-user via LaunchServices)
      activationScripts.postActivation.text = ''
        if [ -d "/Applications/Zed.app" ] || [ -d "/Users/gaurav/Applications/Home Manager Apps/Zed.app" ]; then
          for ext in .md .json .toml .yaml .yml .nix .rs .ts .tsx .js .jsx .go .py .lua .zig .sh .txt; do
            sudo -u gaurav ${pkgs.duti}/bin/duti -s dev.zed.Zed "$ext" all 2>/dev/null || true
          done
        fi
        if [ -d "/Applications/IINA.app" ]; then
          for ext in .mp4 .mkv .mov .webm .avi .flv .m4v; do
            sudo -u gaurav ${pkgs.duti}/bin/duti -s com.colliderli.iina "$ext" all 2>/dev/null || true
          done
        fi
      '';
      stateVersion = 6;
    };
  };
}

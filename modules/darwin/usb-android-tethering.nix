{
  lib,
  pkgs,
  config,
  ...
}:

lib.mkModule {
  globalConfig = config;
  name = "darwin.usb-android-tethering";
  description = "Userspace Android USB tethering daemon for macOS";
  config = {
    environment.systemPackages = [ pkgs.usb-android-tethering ];

    # Runs the daemon directly from the Nix store instead of `usb-android-tethering install`
    # so rebuilds keep the background service in sync with the packaged binary.
    launchd.daemons."usb-android-tethering" = {
      command = "${pkgs.usb-android-tethering}/bin/usb-android-tethering run --log-file /var/log/usb-android-tethering.log";
      serviceConfig = {
        RunAtLoad = true;
        KeepAlive = true;
        ThrottleInterval = 5;
        ProcessType = "Interactive";
        StandardErrorPath = "/var/log/usb-android-tethering.log";
      };
    };
  };
}

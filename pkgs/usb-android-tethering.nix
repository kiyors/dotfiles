{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:

let
  pname = "usb-android-tethering";
  version = "0.2.1";

  src = fetchFromGitHub {
    owner = "frosty-universe";
    repo = "usb-android-tethering";
    rev = "v${version}";
    hash = "sha256-32KlVXLbP1JSyrMvVnamfocrX22btIh/AxrJzvPyYxY=";
  };
in
rustPlatform.buildRustPackage {
  inherit pname version src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  meta = with lib; {
    description = "Android USB (RNDIS/NCM/ECM) tethering for macOS without kernel extensions";
    homepage = "https://github.com/frosty-universe/usb-android-tethering";
    changelog = "https://github.com/frosty-universe/usb-android-tethering/releases/tag/v${version}";
    license = with licenses; [
      mit
      asl20
    ];
    mainProgram = "usb-android-tethering";
    platforms = platforms.darwin;
  };
}

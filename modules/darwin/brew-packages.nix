# Packages shared by homebrew.nix and nanobrew.nix, so switching between
# the two backends installs the same things.
#
# This is plain data, not a module: import it with `import ./brew-packages.nix`.
{
  casks = [
    "iina"
    "blip"
    # "bruno"
    "ghostty"
    "rex-app"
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
    "brave-browser"
    "android-file-transfer"
    # "helium-browser"
    # "keyboardcleantool"
    # "Augani/dory/dory"
    # "abue-ammar/tinycast/tinycast"
    # "netbirdio/tap/netbird-ui"
    # "mhaeuser/mhaeuser/battery-toolkit"
  ];

  brews = [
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
    # "tesseract"
    # "tesseract-lang"
    # "gemini-cli"
    "tree-sitter"
    "docker-buildx"
    "docker-compose"
    "docker-credential-helper"
    "tree-sitter-cli"
    "xcodegen"
    # "netbirdio/tap/netbird"
    # "Arthur-Ficial/tap/apfel"
  ];

  masApps = {
    "WhatsApp Messenger" = 310633997;
    "Xcode" = 497799835;
    "apple developer" = 640199958;
    "TestFlight" = 899247664;
  };
}

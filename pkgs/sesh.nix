{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:
buildGoModule (finalAttrs: {
  pname = "sesh";
  version = "2.39.0";

  src = fetchFromGitHub {
    owner = "joshmedeski";
    repo = "sesh";
    tag = "v${finalAttrs.version}";
    hash = "sha256-GOarTdIel5txY0+1Bu2Pjq9SX+DiwMIOM/Yf6/qBan8=";
  };

  vendorHash = "sha256-q0Epbh69ASkV/KJSKoKzvbUL27OK36YXEuBUPpnB4Eo=";

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${finalAttrs.version}"
  ];

  # Tests expect a real git/tmux/zoxide environment.
  doCheck = false;

  meta = {
    description = "Smart terminal session manager (tmux, herdr, Rex)";
    homepage = "https://github.com/joshmedeski/sesh";
    license = lib.licenses.mit;
    mainProgram = "sesh";
  };
})

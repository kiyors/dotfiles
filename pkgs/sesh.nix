{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:
buildGoModule (finalAttrs: {
  pname = "sesh";
  version = "2.38.0";

  src = fetchFromGitHub {
    owner = "joshmedeski";
    repo = "sesh";
    tag = "v${finalAttrs.version}";
    hash = "sha256-mcZzY8fTAAZvb7v3Z6Qj5gmK5KLWLZfykTp1tM/KEMg=";
  };

  vendorHash = "sha256-l7q2N97OYcb8ycUzyt2R40Tg6DXE1SQwjydUOlOgRZo=";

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

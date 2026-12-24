{
  lib,
  fetchFromGitHub,
  python3Packages,
}:

let
  fastmcpVersion = "4.0.3";
  fastmcpSrc = fetchFromGitHub {
    owner = "PrefectHQ";
    repo = "fastmcp";
    tag = "v${fastmcpVersion}";
    hash = "sha256-WlSOcsePp0hXpwUsmYSrRaj+Amccm0usxf3uXQI7NR4=";
  };

  # nixpkgs currently pins fastmcp 3.4.7, whose fastmcp-slim is marked broken
  # against mcp 2.x. Override locally to 4.0.3 (matching upstream uv.lock).
  fastmcpSlim4 = python3Packages.fastmcp-slim.overridePythonAttrs (old: {
    version = fastmcpVersion;
    src = fastmcpSrc;
    sourceRoot = "${fastmcpSrc.name}/fastmcp_slim";
    patches = [ ];
    dependencies = (old.dependencies or [ ]) ++ [ python3Packages.mcp-types ];
    optional-dependencies = (old.optional-dependencies or { }) // {
      mcp = with python3Packages; [
        exceptiongroup
        httpx2
        mcp
        opentelemetry-api
        starlette
      ];
      client =
        with python3Packages;
        [
          authlib
          py-key-value-aio
        ]
        ++ fastmcpSlim4.optional-dependencies.mcp
        ++ py-key-value-aio.optional-dependencies.filetree
        ++ py-key-value-aio.optional-dependencies.keyring
        ++ py-key-value-aio.optional-dependencies.memory;
      server =
        with python3Packages;
        [
          authlib
          cyclopts
          griffelib
          joserfc
          jsonref
          jsonschema-path
          openapi-pydantic
          packaging
          py-key-value-aio
          pyperclip
          python-multipart
          pyyaml
          uncalled-for
          uvicorn
          watchfiles
          websockets
        ]
        ++ fastmcpSlim4.optional-dependencies.mcp
        ++ py-key-value-aio.optional-dependencies.filetree
        ++ py-key-value-aio.optional-dependencies.keyring
        ++ py-key-value-aio.optional-dependencies.memory;
    };
    doCheck = false;
    meta = old.meta // {
      broken = false;
    };
  });

  fastmcp4 = python3Packages.fastmcp.overridePythonAttrs (old: {
    version = fastmcpVersion;
    src = fastmcpSrc;
    patches = [ ];
    dependencies = [
      fastmcpSlim4
    ]
    ++ fastmcpSlim4.optional-dependencies.client
    ++ fastmcpSlim4.optional-dependencies.server;
    optional-dependencies = (old.optional-dependencies or { }) // {
      inherit (fastmcpSlim4.optional-dependencies)
        anthropic
        apps
        azure
        code-mode
        gemini
        openai
        tasks
        ;
    };
    doCheck = false;
  });
in
python3Packages.buildPythonApplication rec {
  pname = "notebooklm-mcp-cli";
  version = "0.21.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "jacob-bd";
    repo = "gemini-notebook-mcp-cli";
    tag = "v${version}";
    hash = "sha256-HPqWejEK1WNHvKbNAKmd1H8zISgDWn2LrlfMloxwTiM=";
  };

  build-system = with python3Packages; [
    hatchling
  ];

  dependencies =
    with python3Packages;
    [
      httpx
      pydantic
      typer
      rich
      websocket-client
      platformdirs
      fastmcp4
      pyyaml
      tomlkit
      packaging
      questionary
      keyring
      cryptography
      filelock
      pypdf
    ]
    ++ httpx.optional-dependencies.socks;

  pythonImportsCheck = [
    "notebooklm_tools"
    "notebooklm_tools.cli.main"
    "notebooklm_tools.mcp.server"
  ];

  # Tests require network/live authentication or optional dev dependencies
  # such as pexpect/pyte and OS keystore access.
  doCheck = false;

  meta = {
    description = "Unified CLI and MCP server for Google Gemini Notebook (formerly NotebookLM)";
    homepage = "https://github.com/jacob-bd/gemini-notebook-mcp-cli";
    changelog = "https://github.com/jacob-bd/gemini-notebook-mcp-cli/releases/tag/v${version}";
    license = lib.licenses.mit;
    mainProgram = "nlm";
  };
}

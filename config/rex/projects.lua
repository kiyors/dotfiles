-- Fast directory, project (crucible), and git clone workflows.
--
-- Collapses `cd -> mkdir/init/clone -> zoxide add -> new session` into native
-- Rex command-palette prompts (`Alt+N` for the unified menu, or invoke
-- `new_dir`, `new_project`, or `clone_repo` directly / via `rex do`).

local util = require("util")
local templates = require("templates")
local ui = require("lib.ui")
local prompts = require("lib.project_prompts")
local gh_repos = require("lib.gh_repos")

local function open_path_session(path, home, layout_id)
  local windows = nil
  if layout_id ~= nil and layout_id ~= "" and layout_id ~= "single" then
    windows = templates.windows_for(layout_id, path, home)
    if windows == nil then
      error("Unknown layout: " .. tostring(layout_id), 0)
    end
  end
  local label = util.label_for_path(path, home)
  local result = util.select_or_create_session(label, path, windows)
  -- select_or_create_session already registers newly created sessions in zoxide.
  if result ~= nil and not result.created then
    util.zoxide_add(path, home)
  end
  return result
end

local function ensure_dir(path, home, label)
  if util.dir_exists(path, home) then
    return
  end
  local ok, mkdir_err = util.mkdir_p(path, home)
  if not ok then
    error("Could not create " .. label .. ": " .. tostring(mkdir_err), 0)
  end
end

local function ensure_parent(root, home)
  ensure_dir(root, home, "parent directory")
end

local function run_new_dir(ctx, args)
  local home = os.getenv("HOME") or ""
  local root = prompts.pick_root(ctx, home, args and args.root)
  if root == nil then
    return nil
  end
  local name = prompts.prompt_name("New directory", "my-dir or client/app", args and args.name)
  if name == nil then
    return nil
  end

  local target = root .. "/" .. name
  ensure_dir(target, home, "directory")
  return open_path_session(target, home, args and args.layout)
end

local function run_new_project(ctx, args)
  local home = os.getenv("HOME") or ""
  local root = prompts.pick_root(ctx, home, args and args.root)
  if root == nil then
    return nil
  end
  local name = prompts.prompt_name("New project", "my-project", args and args.name)
  if name == nil then
    return nil
  end
  local template = prompts.pick_crucible_template(home, args and args.template)
  if template == nil then
    return nil
  end

  local target = root .. "/" .. name
  if util.dir_exists(target, home) then
    error("Directory already exists: " .. util.display_path(target, home), 0)
  end

  -- crucible init creates the target directory itself, so only ensure root exists.
  ensure_parent(root, home)

  local crucible_bin = util.resolve_executable("crucible", home)
  local res, exec_err = rex.exec({ crucible_bin, "init", target, template }, { timeout = 120 })
  if res == nil or not res.ok then
    error(
      "crucible init failed: " .. tostring(exec_err or (res and res.stderr) or "unknown error"),
      0
    )
  end

  if not util.dir_exists(target .. "/.git", home) then
    local git_bin = util.resolve_executable("git", home)
    local git_res, git_err = rex.exec({ git_bin, "-C", target, "init" }, { timeout = 15 })
    if git_res == nil or not git_res.ok then
      rex.log(
        "warn",
        "new_project: git init failed: " .. tostring(git_err or (git_res and git_res.stderr) or "")
      )
    end
  end

  return open_path_session(target, home, args and args.layout)
end

local function run_new_project_cmd(ctx, args)
  local home = os.getenv("HOME") or ""
  local root = prompts.pick_root(ctx, home, args and args.root)
  if root == nil then
    return nil
  end
  local name = prompts.prompt_name("New project", "astro-test or app", args and args.name)
  if name == nil then
    return nil
  end
  local cmd = prompts.pick_scaffold_cmd(name, args and args.cmd)
  if cmd == nil then
    return nil
  end

  local target = root .. "/" .. name
  if util.dir_exists(target, home) then
    error("Directory already exists: " .. util.display_path(target, home), 0)
  end

  ensure_dir(target, home, "directory")

  local shell = os.getenv("SHELL")
  if shell == nil or shell == "" then
    shell = util.resolve_executable("zsh", home)
    if shell:sub(1, 1) ~= "/" then
      shell = "/bin/sh"
    end
  end

  -- Runs the interactive scaffold CLI live inside the new directory, then
  -- replaces the subshell with a normal login shell in that same directory.
  local windows = {
    {
      label = "main",
      layout = util.shell_block(target, { shell, "-lc", cmd .. '; exec "$0" -l', shell }, home),
    },
  }
  local label = util.label_for_path(target, home)
  return util.select_or_create_session(label, target, windows)
end

local function run_clone_repo(ctx, args)
  local home = os.getenv("HOME") or ""
  local root = prompts.pick_root(ctx, home, args and args.root)
  if root == nil then
    return nil
  end

  local raw_repo = args and args.repo or nil
  local interactive = raw_repo == nil or util.trim(raw_repo) == ""
  if interactive then
    raw_repo = gh_repos.prompt(home, root, args and args.refresh == true)
    if raw_repo == nil then
      return nil
    end
  end

  local parsed, parse_err = prompts.parse_clone_spec(raw_repo, args and args.name)
  if parsed == nil then
    error(parse_err, 0)
  end

  local target = root .. "/" .. parsed.name
  if util.dir_exists(target, home) then
    if not interactive then
      error("Directory already exists: " .. util.display_path(target, home), 0)
    end
    local answer = ui.pick({
      title = "Already exists: " .. util.display_path(target, home),
      confirm = "Select",
      items = {
        { id = "open", title = "Open existing directory", icon = "folder" },
        { id = "cancel", title = "Cancel" },
      },
    }, "existing directory prompt")
    if answer == "open" then
      return open_path_session(target, home, args and args.layout)
    end
    return nil
  end

  ensure_parent(root, home)

  local cmd
  if parsed.kind == "gh" then
    cmd = { util.resolve_executable("gh", home), "repo", "clone", parsed.spec, target }
  else
    cmd = { util.resolve_executable("git", home), "clone", parsed.spec, target }
  end

  local res, exec_err = rex.exec(cmd, { timeout = 300 })
  if res == nil or not res.ok then
    error("clone failed: " .. tostring(exec_err or (res and res.stderr) or "unknown error"), 0)
  end

  return open_path_session(target, home, args and args.layout)
end

rex.action({
  name = "new_dir",
  title = "New Directory & Session",
  description = "Create a directory under a chosen root, register it in zoxide, and open a Rex session.",
  category = "Sessions",
  keywords = "mkdir new directory folder zoxide create session",
  args = {
    root = "string?",
    name = "string?",
    layout = "string?",
  },
  run = run_new_dir,
})

rex.action({
  name = "new_project",
  title = "New Project (crucible)",
  description = "Scaffold a project with crucible init, run git init, register in zoxide, and open a Rex session.",
  category = "Sessions",
  keywords = "project scaffold crucible flake init git zoxide create session",
  args = {
    root = "string?",
    name = "string?",
    template = "string?",
    layout = "string?",
  },
  run = run_new_project,
})

rex.action({
  name = "new_project_cmd",
  title = "New Project (Interactive CLI)",
  description = "Create a directory, register in zoxide, open a session, and run a scaffold command (pnpm create astro@latest, vite, cargo, uv, etc.) live.",
  category = "Sessions",
  keywords = "pnpm npm bun create astro vite next t3 cargo uv go scaffold playground project session",
  args = {
    root = "string?",
    name = "string?",
    cmd = "string?",
  },
  run = run_new_project_cmd,
})

rex.action({
  name = "clone_repo",
  title = "Clone Repository & Session",
  description = "Clone a git repository or GitHub owner/repo under a chosen root, register in zoxide, and open a Rex session.",
  category = "Sessions",
  keywords = "git gh clone repo repository github zoxide session",
  args = {
    root = "string?",
    repo = "string?",
    name = "string?",
    layout = "string?",
    refresh = "boolean?",
  },
  run = run_clone_repo,
})

rex.action({
  name = "new_workspace",
  title = "New Directory, Project, or Clone…",
  description = "Create a directory, scaffold a crucible project, or clone a repo and jump into a session.",
  category = "Sessions",
  keywords = "new create mkdir project crucible clone git repo workspace session",
  run = function(ctx)
    local choice = ui.pick({
      title = "New workspace",
      placeholder = "Choose what to create",
      confirm = "Continue",
      items = {
        {
          id = "dir",
          title = "New directory",
          subtitle = "mkdir -p, zoxide add, open session",
          icon = "folder",
        },
        {
          id = "project",
          title = "New project (crucible)",
          subtitle = "crucible init, git init, zoxide add, open session",
          icon = "code",
        },
        {
          id = "cmd",
          title = "New project (CLI / playground)",
          subtitle = "mkdir -p, zoxide add, run pnpm/vite/cargo/etc. live in session",
          icon = "terminal",
        },
        {
          id = "clone",
          title = "Clone repository",
          subtitle = "git / gh clone, zoxide add, open session",
          icon = "branch",
        },
      },
    }, "new workspace picker")
    if choice == "dir" then
      return run_new_dir(ctx)
    elseif choice == "project" then
      return run_new_project(ctx)
    elseif choice == "cmd" then
      return run_new_project_cmd(ctx)
    elseif choice == "clone" then
      return run_clone_repo(ctx)
    end
    return nil
  end,
})

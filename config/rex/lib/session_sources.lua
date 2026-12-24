-- Session discovery sources: sesh.toml, zoxide, home dirs, and git repos.
--
-- Runs zoxide and fd scans in parallel via rex.exec.start so `Alt+F` pays
-- max(t) instead of sum(t).

local util = require("util")

local M = {}

local default_sessions = {
  { name = "dotfiles", path = "~/dotfiles" },
  { name = "dotfiles/nvim", path = "~/dotfiles/config/nvim" },
  { name = "Downloads", path = "~/Downloads" },
  { name = "Documents", path = "~/Documents" },
  { name = "workspace", path = "~/workspace" },
}

local function sesh_config_paths(home)
  local paths = {}
  if home == "" then
    return paths
  end
  local xdg_config = os.getenv("XDG_CONFIG_HOME")
  if xdg_config ~= nil and xdg_config ~= "" then
    paths[#paths + 1] = xdg_config .. "/sesh/sesh.toml"
  end
  paths[#paths + 1] = home .. "/.config/sesh/sesh.toml"
  paths[#paths + 1] = home .. "/dotfiles/config/sesh/sesh.toml"
  return paths
end

function M.read_sesh_sessions(home)
  local f = nil
  for _, path in ipairs(sesh_config_paths(home)) do
    f = io.open(path, "r")
    if f ~= nil then
      break
    end
  end

  local entries = {}
  if f ~= nil then
    local current = nil
    local function flush()
      if current ~= nil and current.path ~= nil then
        entries[#entries + 1] = current
      end
    end
    for raw in f:lines() do
      local line = util.trim(raw:gsub("#.*$", ""))
      if line == "[[session]]" then
        flush()
        current = {}
      elseif line:sub(1, 1) == "[" then
        flush()
        current = nil
      elseif current ~= nil then
        local key, val = line:match('^([%w_]+)%s*=%s*"([^"]*)"$')
        if key == "name" then
          current.name = val
        elseif key == "path" then
          current.path = util.normalize_path(val, home)
        end
      end
    end
    flush()
    f:close()
  end

  if #entries == 0 then
    for _, entry in ipairs(default_sessions) do
      entries[#entries + 1] = {
        name = entry.name,
        path = util.normalize_path(entry.path, home),
      }
    end
  end
  return entries
end

local function is_hidden_relpath(rel)
  for part in rel:gmatch("[^/]+") do
    if part:sub(1, 1) == "." then
      return true
    end
  end
  return false
end

-- Returns candidate directories in priority order: config -> zoxide -> dir -> repo.
-- Launches zoxide and both fd scans concurrently before waiting on any of them.
function M.discover_dirs(home, config_entries)
  local zoxide_bin = util.resolve_executable("zoxide", home)
  local zoxide_env = util.zoxide_env(home)
  local zoxide_handle =
    rex.exec.start({ zoxide_bin, "query", "-l" }, zoxide_env ~= nil and { env = zoxide_env } or nil)

  local dirs_handle, git_handle = nil, nil
  if home ~= "" then
    local fd_bin = util.resolve_executable("fd", home)
    dirs_handle = rex.exec.start({ fd_bin, "-d", "2", "-t", "d", "-E", "Library", ".", home })
    git_handle = rex.exec.start({
      fd_bin,
      "-H",
      "-d",
      "4",
      "-t",
      "d",
      "-E",
      "Library",
      "--prune",
      "^\\.git$",
      home,
    })
  end

  local results = {}
  for _, entry in ipairs(config_entries) do
    results[#results + 1] = { path = entry.path, label = entry.name, source = "config" }
  end
  for _, dir in ipairs(util.collect_lines(zoxide_handle)) do
    results[#results + 1] = { path = dir, source = "zoxide" }
  end
  for _, dir in ipairs(util.collect_lines(dirs_handle)) do
    results[#results + 1] = { path = dir, source = "dir" }
  end
  for _, git_marker in ipairs(util.collect_lines(git_handle)) do
    local repo = util.normalize_path(git_marker, home):match("^(.*)/%.git$")
    if repo ~= nil and not is_hidden_relpath(util.display_path(repo, home)) then
      results[#results + 1] = { path = repo, source = "repo" }
    end
  end
  return results
end

return M

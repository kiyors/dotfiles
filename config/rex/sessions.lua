-- Session finder and repo-root jumper (inspired by sesh / zoxide).
--
-- Collects directories from ~/.config/sesh/sesh.toml (falling back to the
-- inline favorites when sesh isn't installed), zoxide, and ~ via fd, plus git
-- repository roots and active Rex sessions, then switches to an existing
-- matching Rex session or creates a new one there.

local util = require("util")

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

local function read_sesh_sessions(home)
  local f = nil
  for _, path in ipairs(sesh_config_paths(home)) do
    f = io.open(path, "r")
    if f ~= nil then
      break
    end
  end
  if f == nil then
    return {}
  end

  local entries = {}
  local current = nil
  for raw in f:lines() do
    local line = util.trim(raw:gsub("#.*$", ""))
    if line ~= "" then
      if line == "[[session]]" then
        if current ~= nil and current.path ~= nil then
          entries[#entries + 1] = current
        end
        current = {}
      elseif line:sub(1, 1) == "[" then
        if current ~= nil and current.path ~= nil then
          entries[#entries + 1] = current
        end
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
  end
  if current ~= nil and current.path ~= nil then
    entries[#entries + 1] = current
  end
  f:close()
  return entries
end

rex.action({
  name = "find_session",
  title = "Find or Create Session",
  description = "Pick a directory from sesh.toml, zoxide, or ~ and open or create a session.",
  category = "Sessions",
  keywords = "session sesh zoxide directory project find create",
  args = {
    target = "string?",
  },
  run = function(_, args)
    local home = os.getenv("HOME") or ""

    local session_list, list_err = rex.call("session.list")
    if session_list == nil then
      error(list_err, 0)
    end
    local sessions_by_label = {}
    for _, s in ipairs(session_list.sessions or {}) do
      if s.label ~= nil and s.label ~= "" then
        sessions_by_label[s.label] = s.session_id
      end
    end

    local function open_raw_target(raw)
      local text = util.trim(type(raw) == "string" and raw or "")
      if text == "" then
        return nil
      end
      local target_label, target_cwd
      if text:sub(1, 1) == "/" or text:sub(1, 2) == "~/" or text == "~" then
        target_cwd = util.normalize_path(text, home)
        target_label = util.label_for_path(target_cwd, home)
      else
        target_label = text
        target_cwd = home ~= "" and home or nil
      end
      return util.select_or_create_session(
        target_label,
        target_cwd,
        nil,
        sessions_by_label[target_label]
      )
    end

    local config_entries = read_sesh_sessions(home)
    if #config_entries == 0 then
      for _, entry in ipairs(default_sessions) do
        config_entries[#config_entries + 1] = {
          name = entry.name,
          path = util.normalize_path(entry.path, home),
        }
      end
    end

    local requested = args and args.target or nil
    if requested ~= nil and util.trim(requested) ~= "" then
      local key = util.trim(requested)
      if sessions_by_label[key] ~= nil then
        return util.select_or_create_session(key, nil, nil, sessions_by_label[key])
      end
      for _, entry in ipairs(config_entries) do
        if entry.name == key then
          return util.select_or_create_session(
            entry.name,
            entry.path,
            nil,
            sessions_by_label[entry.name]
          )
        end
      end
      return open_raw_target(key)
    end

    local items = {}
    local by_id = {}
    local seen_paths = {}
    local covered_sessions = {}
    local max_items = 2000

    local function add_entry(path, label, source)
      if #items >= max_items then
        return
      end
      local norm = util.normalize_path(path, home)
      if norm == "" or seen_paths[norm] then
        return
      end
      seen_paths[norm] = true

      local session_label = (label ~= nil and label ~= "") and label
        or util.label_for_path(norm, home)
      local existing_id = sessions_by_label[session_label]
      if existing_id ~= nil then
        covered_sessions[existing_id] = true
      end
      local id = "dir:" .. norm
      items[#items + 1] = {
        id = id,
        title = session_label,
        subtitle = util.display_path(norm, home),
        icon = existing_id ~= nil and "terminal" or "folder",
        detail = existing_id ~= nil and "active" or source,
      }
      by_id[id] = {
        label = session_label,
        path = norm,
        session_id = existing_id,
      }
    end

    for _, entry in ipairs(config_entries) do
      add_entry(entry.path, entry.name, "config")
    end

    local zoxide_bin = util.resolve_executable("zoxide", home)
    local zoxide_data_dir = util.zoxide_data_dir(home)
    local zoxide_opts = nil
    if zoxide_data_dir ~= nil then
      zoxide_opts = { env = { _ZO_DATA_DIR = zoxide_data_dir } }
    end
    for _, dir in ipairs(util.exec_lines({ zoxide_bin, "query", "-l" }, zoxide_opts)) do
      add_entry(dir, nil, "zoxide")
    end

    if home ~= "" and #items < max_items then
      local fd_bin = util.resolve_executable("fd", home)
      for _, dir in
        ipairs(util.exec_lines({ fd_bin, "-d", "2", "-t", "d", "-E", "Library", ".", home }))
      do
        add_entry(dir, nil, "dir")
      end

      -- Project folders often sit one level deeper (personal/projects/<name>).
      -- Add git repo roots without flooding the list with their subfolders.
      for _, git_marker in
        ipairs(util.exec_lines({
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
        }))
      do
        local marker = util.normalize_path(git_marker, home)
        local repo = marker:match("^(.*)/%.git$")
        if repo ~= nil then
          local rel = util.display_path(repo, home)
          local hidden = false
          for part in rel:gmatch("[^/]+") do
            if part:sub(1, 1) == "." then
              hidden = true
              break
            end
          end
          if not hidden then
            add_entry(repo, nil, "repo")
          end
        end
      end
    end

    -- Existing sessions with custom labels (or directories not in the scan)
    -- still belong in the picker.
    local active_entries = {}
    for _, s in ipairs(session_list.sessions or {}) do
      if
        s.label ~= nil
        and s.label ~= ""
        and s.session_id ~= nil
        and not covered_sessions[s.session_id]
      then
        local id = "session:" .. s.session_id
        active_entries[#active_entries + 1] = {
          id = id,
          title = s.label,
          subtitle = "Active session",
          icon = "terminal",
          detail = "active",
        }
        by_id[id] = {
          label = s.label,
          path = nil,
          session_id = s.session_id,
        }
      end
    end
    for i = #active_entries, 1, -1 do
      table.insert(items, 1, active_entries[i])
    end

    local picked, why, detail = rex.ui.pick({
      title = "Find or Create Session",
      placeholder = "Filter sessions, or type a path or name",
      confirm = "Open",
      allow_other = true,
      items = items,
    })
    if picked == nil then
      if why == "cancelled" or why == "timeout" then
        return nil
      end
      error("session picker: " .. tostring(why) .. (detail and (": " .. detail) or ""), 0)
    end

    local chosen = type(picked) == "string" and by_id[picked] or nil
    local target_label
    local target_cwd
    local existing_id

    if chosen ~= nil then
      return util.select_or_create_session(chosen.label, chosen.path, nil, chosen.session_id)
    end
    return open_raw_target(type(picked) == "table" and picked.text or picked)
  end,
})

rex.action({
  name = "open_repo_root_session",
  title = "Open Git Repo Root Session",
  description = "Switch to or create a Rex session at the active pane's git repository root.",
  category = "Sessions",
  keywords = "git repo root worktree session sesh",
  run = function(ctx)
    local home = os.getenv("HOME") or ""
    local cwd = util.active_block_cwd(ctx, home)
    if cwd == nil then
      error("Could not determine active pane directory", 0)
    end
    local git_bin = util.resolve_executable("git", home)
    local lines = util.exec_lines({ git_bin, "-C", cwd, "rev-parse", "--show-toplevel" })
    if #lines == 0 then
      error("Not inside a git repository: " .. util.display_path(cwd, home), 0)
    end
    local root = util.normalize_path(lines[1], home)
    return util.select_or_create_session(util.label_for_path(root, home), root)
  end,
})

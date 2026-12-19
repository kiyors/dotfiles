-- Session finder and repo-root jumper (inspired by sesh / zoxide).
--
-- Collects directories from ~/.config/sesh/sesh.toml (falling back to the
-- inline favorites when sesh isn't installed), zoxide, and ~ via fd, then
-- switches to an existing matching Rex session or creates a new one there.

local util = require("util")

local default_sessions = {
  { name = "dotfiles", path = "~/dotfiles" },
  { name = "dotfiles/nvim", path = "~/dotfiles/config/nvim" },
  { name = "Downloads", path = "~/Downloads" },
  { name = "Documents", path = "~/Documents" },
  { name = "workspace", path = "~/workspace" },
}

local function read_sesh_sessions(home)
  if home == "" then
    return {}
  end
  local f = io.open(home .. "/.config/sesh/sesh.toml", "r")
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
  run = function()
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

    local items = {}
    local by_id = {}
    local seen_paths = {}
    local max_items = 100

    local function add_entry(path, label, source)
      if #items >= max_items then
        return
      end
      local norm = util.normalize_path(path, home)
      if norm == "" or seen_paths[norm] then
        return
      end
      seen_paths[norm] = true

      local session_label = (label ~= nil and label ~= "") and label or util.label_for_path(norm, home)
      local existing_id = sessions_by_label[session_label]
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

    local config_entries = read_sesh_sessions(home)
    if #config_entries == 0 then
      for _, entry in ipairs(default_sessions) do
        config_entries[#config_entries + 1] = {
          name = entry.name,
          path = util.normalize_path(entry.path, home),
        }
      end
    end
    for _, entry in ipairs(config_entries) do
      add_entry(entry.path, entry.name, "config")
    end

    local zoxide_bin = util.resolve_executable("zoxide", home)
    for _, dir in ipairs(util.exec_lines({ zoxide_bin, "query", "-l" })) do
      add_entry(dir, nil, "zoxide")
    end

    if home ~= "" and #items < max_items then
      local fd_bin = util.resolve_executable("fd", home)
      for _, dir in ipairs(util.exec_lines({ fd_bin, "-d", "2", "-t", "d", "-E", "Library", ".", home })) do
        add_entry(dir, nil, "dir")
      end
    end

    local picked, why, detail = rex.ui.pick({
      title = "Find or Create Session",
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
      target_label = chosen.label
      target_cwd = chosen.path
      existing_id = chosen.session_id
    else
      local raw_text = type(picked) == "table" and picked.text or picked
      local text = util.trim(type(raw_text) == "string" and raw_text or "")
      if text == "" then
        return nil
      end
      if text:sub(1, 1) == "/" or text:sub(1, 2) == "~/" or text == "~" then
        target_cwd = util.normalize_path(text, home)
        target_label = util.label_for_path(target_cwd, home)
      else
        target_label = text
        target_cwd = home ~= "" and home or nil
      end
      existing_id = sessions_by_label[target_label]
    end

    return util.select_or_create_session(target_label, target_cwd, nil, existing_id)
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

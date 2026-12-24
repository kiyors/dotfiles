-- Session finder and repo-root jumper (inspired by sesh / zoxide).
--
-- Collects directories from ~/.config/sesh/sesh.toml (falling back to inline
-- favorites), zoxide, and ~ via fd (in parallel), plus active Rex sessions,
-- then switches to an existing matching session or creates a new one there.

local util = require("util")
local ui = require("lib.ui")
local sources = require("lib.session_sources")

local max_items = 2000

local function list_sessions_by_label()
  local session_list, list_err = rex.call("session.list")
  if session_list == nil then
    error(list_err, 0)
  end
  local by_label = {}
  for _, s in ipairs(session_list.sessions or {}) do
    if s.label ~= nil and s.label ~= "" then
      by_label[s.label] = s.session_id
    end
  end
  return session_list.sessions or {}, by_label
end

local function open_raw_target(raw, home, sessions_by_label, allow_prompt)
  local text = util.trim(type(raw) == "string" and raw or "")
  if text == "" then
    return nil
  end
  local target_label, target_cwd
  if text:sub(1, 1) == "/" or text:sub(1, 2) == "~/" or text == "~" then
    target_cwd = util.normalize_path(text, home)
    if not util.dir_exists(target_cwd, home) then
      if not allow_prompt then
        error("Directory does not exist: " .. util.display_path(target_cwd, home), 0)
      end
      local choice = ui.pick({
        title = "Create directory " .. util.display_path(target_cwd, home) .. "?",
        confirm = "Select",
        items = {
          { id = "create", title = "Create directory & open session", icon = "plus" },
          { id = "cancel", title = "Cancel" },
        },
      }, "create prompt")
      if choice ~= "create" then
        return nil
      end
      local ok, mkdir_err = util.mkdir_p(target_cwd, home)
      if not ok then
        error("Could not create directory: " .. tostring(mkdir_err), 0)
      end
    end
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
    local sessions, sessions_by_label = list_sessions_by_label()
    local config_entries = sources.read_sesh_sessions(home)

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
      return open_raw_target(key, home, sessions_by_label, false)
    end

    local items = {}
    local by_id = {}
    local seen_paths = {}
    local covered_sessions = {}

    for _, entry in ipairs(sources.discover_dirs(home, config_entries)) do
      if #items >= max_items then
        break
      end
      local norm = util.normalize_path(entry.path, home)
      if norm ~= "" and not seen_paths[norm] then
        seen_paths[norm] = true
        local session_label = (entry.label ~= nil and entry.label ~= "") and entry.label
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
          detail = existing_id ~= nil and "active" or entry.source,
        }
        by_id[id] = { label = session_label, path = norm, session_id = existing_id }
      end
    end

    -- Prepend active sessions with custom labels or directories outside the scan.
    local active_entries = {}
    for _, s in ipairs(sessions) do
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
        by_id[id] = { label = s.label, path = nil, session_id = s.session_id }
      end
    end
    for i = #active_entries, 1, -1 do
      table.insert(items, 1, active_entries[i])
    end

    local picked = ui.pick({
      title = "Find or Create Session",
      placeholder = "Filter sessions, or type a path or name",
      confirm = "Open",
      allow_other = true,
      items = items,
    }, "session picker")
    if picked == nil then
      return nil
    end

    local chosen = type(picked) == "string" and by_id[picked] or nil
    if chosen ~= nil then
      return util.select_or_create_session(chosen.label, chosen.path, nil, chosen.session_id)
    end
    return open_raw_target(ui.value(picked), home, sessions_by_label, true)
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

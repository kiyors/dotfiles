-- Session finder and creator (inspired by sesh / zoxide).
--
-- Collects directories from ~/.config/sesh/sesh.toml, zoxide, and ~ via fd,
-- switches to an existing matching Rex session or creates a new one there.

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function normalize_path(path, home)
  local p = trim(path or "")
  if home ~= "" then
    if p == "~" then
      p = home
    elseif p:sub(1, 2) == "~/" then
      p = home .. p:sub(2)
    end
  end
  if #p > 1 then
    p = p:gsub("/+$", "")
  end
  return p
end

local function display_path(path, home)
  if home ~= "" then
    if path == home then
      return "~"
    end
    if path:sub(1, #home + 1) == home .. "/" then
      return "~" .. path:sub(#home + 1)
    end
  end
  return path
end

local function label_for_path(path, home)
  local rel = display_path(path, home)
  if rel == "~" then
    return "home"
  end
  if rel:sub(1, 2) == "~/" then
    rel = rel:sub(3)
  end
  local parts = {}
  for part in rel:gmatch("[^/]+") do
    parts[#parts + 1] = part
  end
  if #parts >= 2 then
    return parts[#parts - 1] .. "/" .. parts[#parts]
  end
  return parts[1] or path
end

local function resolve_executable(name, home)
  local user = os.getenv("USER") or ""
  local candidates = {}
  if user ~= "" then
    candidates[#candidates + 1] = "/etc/profiles/per-user/" .. user .. "/bin/" .. name
  end
  if home ~= "" then
    candidates[#candidates + 1] = home .. "/.nix-profile/bin/" .. name
  end
  candidates[#candidates + 1] = "/run/current-system/sw/bin/" .. name
  candidates[#candidates + 1] = "/opt/homebrew/bin/" .. name
  candidates[#candidates + 1] = "/opt/nanobrew/prefix/bin/" .. name
  candidates[#candidates + 1] = "/usr/local/bin/" .. name

  for _, path in ipairs(candidates) do
    local f = io.open(path, "rb")
    if f ~= nil then
      f:close()
      return path
    end
  end
  return name
end

local function exec_lines(argv)
  local handle = rex.exec.start(argv)
  if handle == nil then
    return {}
  end
  local res = handle:wait()
  if res == nil or not res.ok or res.stdout == nil then
    return {}
  end
  local lines = {}
  for line in res.stdout:gmatch("[^\r\n]+") do
    local trimmed = trim(line)
    if trimmed ~= "" then
      lines[#lines + 1] = trimmed
    end
  end
  return lines
end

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
    local line = trim(raw:gsub("#.*$", ""))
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
          current.path = normalize_path(val, home)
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
      local norm = normalize_path(path, home)
      if norm == "" or seen_paths[norm] then
        return
      end
      seen_paths[norm] = true

      local session_label = (label ~= nil and label ~= "") and label or label_for_path(norm, home)
      local existing_id = sessions_by_label[session_label]
      local id = "dir:" .. norm
      local item = {
        id = id,
        title = session_label,
        subtitle = display_path(norm, home),
        icon = existing_id ~= nil and "terminal" or "folder",
        detail = existing_id ~= nil and "active" or source,
      }
      items[#items + 1] = item
      by_id[id] = {
        label = session_label,
        path = norm,
        session_id = existing_id,
      }
    end

    for _, entry in ipairs(read_sesh_sessions(home)) do
      add_entry(entry.path, entry.name, "config")
    end

    local zoxide_bin = resolve_executable("zoxide", home)
    for _, dir in ipairs(exec_lines({ zoxide_bin, "query", "-l" })) do
      add_entry(dir, nil, "zoxide")
    end

    if home ~= "" and #items < max_items then
      local fd_bin = resolve_executable("fd", home)
      for _, dir in ipairs(exec_lines({ fd_bin, "-d", "2", "-t", "d", "-E", "Library", ".", home })) do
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
      local text = trim(type(raw_text) == "string" and raw_text or "")
      if text == "" then
        return nil
      end
      if text:sub(1, 1) == "/" or text:sub(1, 2) == "~/" or text == "~" then
        target_cwd = normalize_path(text, home)
        target_label = label_for_path(target_cwd, home)
      else
        target_label = text
        target_cwd = home ~= "" and home or nil
      end
      existing_id = sessions_by_label[target_label]
    end

    if existing_id ~= nil then
      rex.client.queue("session.select", { session_id = existing_id })
      return { session_id = existing_id, created = false }
    end

    local block_opts = target_cwd ~= nil and { cwd = target_cwd } or nil
    local created, create_err = rex.call("session.create", {
      label = target_label,
      initial_windows = {
        {
          layout = rex.layout.block({
            flavor = "com.superlogical.terminal.shell",
            options = block_opts,
          }),
        },
      },
    })
    if created == nil then
      error(create_err, 0)
    end

    rex.client.queue("session.select", { session_id = created.session_id })
    return { session_id = created.session_id, created = true }
  end,
})

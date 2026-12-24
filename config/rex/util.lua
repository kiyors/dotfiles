-- Shared helpers for Rex Lua modules.

local M = {}

function M.trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.normalize_path(path, home)
  local p = M.trim(path or "")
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

function M.display_path(path, home)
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

function M.label_for_path(path, home)
  local rel = M.display_path(path, home)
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

local exec_cache = {}

function M.resolve_executable(name, home)
  local cache_key = (home or "") .. "\0" .. name
  local cached = exec_cache[cache_key]
  if cached ~= nil then
    return cached
  end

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
  candidates[#candidates + 1] = "/usr/bin/" .. name
  candidates[#candidates + 1] = "/bin/" .. name

  for _, path in ipairs(candidates) do
    local f = io.open(path, "rb")
    if f ~= nil then
      f:close()
      exec_cache[cache_key] = path
      return path
    end
  end
  return name
end

-- zoxide reads _ZO_DATA_DIR, but Rex's server does not inherit shell exports.
-- zsh sets _ZO_DATA_DIR to ~/.config/zoxide, so look there when the variable
-- is missing from the server's environment.
function M.zoxide_data_dir(home)
  local env_dir = os.getenv("_ZO_DATA_DIR")
  if env_dir ~= nil and env_dir ~= "" then
    return env_dir
  end
  if home ~= "" then
    local candidate = home .. "/.config/zoxide"
    for _, name in ipairs({ "db.zo", "db.txt" }) do
      local f = io.open(candidate .. "/" .. name, "rb")
      if f ~= nil then
        f:close()
        return candidate
      end
    end
  end
  return nil
end

function M.zoxide_env(home)
  local data_dir = M.zoxide_data_dir(home)
  if data_dir ~= nil then
    return { _ZO_DATA_DIR = data_dir }
  end
  return nil
end

function M.collect_lines(handle)
  if handle == nil then
    return {}
  end
  local res = handle:wait()
  if res == nil or not res.ok or res.stdout == nil then
    return {}
  end
  local lines = {}
  for line in res.stdout:gmatch("[^\r\n]+") do
    local trimmed = M.trim(line)
    if trimmed ~= "" then
      lines[#lines + 1] = trimmed
    end
  end
  return lines
end

function M.exec_lines(argv, opts)
  return M.collect_lines(rex.exec.start(argv, opts))
end

function M.decode_file_url(raw)
  local path = raw:match("^file://[^/]*(/.*)$")
  if path ~= nil then
    return (
      path:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
      end)
    )
  end
  return raw
end

function M.active_block_cwd(ctx, home)
  if ctx.block_id ~= nil then
    local pwd = rex.block.call("com.superlogical.terminal", "pwd", {
      block_id = ctx.block_id,
    })
    if pwd ~= nil and type(pwd.pwd) == "string" and pwd.pwd ~= "" then
      return M.normalize_path(M.decode_file_url(pwd.pwd), home)
    end

    local proc = rex.block.call("com.superlogical.terminal", "process", {
      block_id = ctx.block_id,
    })
    local fg_cwd = proc and proc.foreground and proc.foreground.cwd
    if type(fg_cwd) == "string" and fg_cwd ~= "" then
      return M.normalize_path(fg_cwd, home)
    end
  end
  return home ~= "" and home or nil
end

function M.shell_block(cwd, command, home)
  local opts = {}
  if cwd ~= nil and cwd ~= "" then
    opts.cwd = cwd
  end
  if command ~= nil and #command > 0 then
    local resolved = { M.resolve_executable(command[1], home or "") }
    for i = 2, #command do
      resolved[i] = command[i]
    end
    opts.command = resolved
  end
  return rex.layout.block({
    flavor = "com.superlogical.terminal.shell",
    options = next(opts) ~= nil and opts or nil,
  })
end

function M.dir_exists(path, home)
  if path == nil or path == "" then
    return false
  end
  -- Zero-subprocess directory probe on Unix (EISDIR == 21 on macOS/Linux).
  local f, _, ocode = io.open(path, "r")
  if f ~= nil then
    local _, rerr, rcode = f:read(0)
    f:close()
    if rcode == 21 or (type(rerr) == "string" and rerr:lower():find("is a directory", 1, true)) then
      return true
    end
    return false
  end
  if ocode == 2 then
    return false
  end
  local test_bin = M.resolve_executable("test", home or os.getenv("HOME") or "")
  local res = rex.exec({ test_bin, "-d", path }, { timeout = 5 })
  return res ~= nil and res.ok == true
end

function M.mkdir_p(path, home)
  if path == nil or path == "" then
    return false, "empty directory path"
  end
  local mkdir_bin = M.resolve_executable("mkdir", home or os.getenv("HOME") or "")
  local res, err = rex.exec({ mkdir_bin, "-p", path }, { timeout = 10 })
  if res ~= nil and res.ok then
    return true
  end
  return false, err or (res and res.stderr) or ("mkdir failed for " .. path)
end

function M.list_dir_set(path, home)
  local entries = {}
  local resolved_home = home or os.getenv("HOME") or ""
  if not M.dir_exists(path, resolved_home) then
    return entries
  end
  local ls_bin = M.resolve_executable("ls", resolved_home)
  for _, name in ipairs(M.exec_lines({ ls_bin, "-1", path })) do
    entries[name] = true
  end
  return entries
end

function M.zoxide_add(path, home)
  local resolved_home = home or os.getenv("HOME") or ""
  local norm = M.normalize_path(path, resolved_home)
  if norm == "" or (resolved_home ~= "" and norm == resolved_home) then
    return false
  end
  local zoxide_bin = M.resolve_executable("zoxide", resolved_home)
  local opts = { timeout = 5, env = M.zoxide_env(resolved_home) }
  local res = rex.exec({ zoxide_bin, "add", norm }, opts)
  return res ~= nil and res.ok == true
end

function M.select_or_create_session(label, cwd, initial_windows, known_id)
  local existing_id = known_id
  if existing_id == nil then
    local session_list, list_err = rex.call("session.list")
    if session_list == nil then
      error(list_err, 0)
    end
    for _, s in ipairs(session_list.sessions or {}) do
      if s.label == label then
        existing_id = s.session_id
        break
      end
    end
  end

  if existing_id ~= nil then
    rex.client.queue("session.select", { session_id = existing_id })
    return { session_id = existing_id, created = false }
  end

  local windows = initial_windows or {
    { layout = M.shell_block(cwd) },
  }
  local created, create_err = rex.call("session.create", {
    label = label,
    initial_windows = windows,
  })
  if created == nil then
    error(create_err, 0)
  end

  if cwd ~= nil and cwd ~= "" then
    M.zoxide_add(cwd)
  end
  rex.client.queue("session.select", { session_id = created.session_id })
  return { session_id = created.session_id, created = true }
end

return M

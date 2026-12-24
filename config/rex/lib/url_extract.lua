-- Scrollback reading and pure-Lua URL extraction for Rex terminal blocks.

local M = {}

local terminal = "com.superlogical.terminal"

function M.read_scrollback(block_id, limit)
  local first = math.min(64 * 1024, limit)
  local chunk = 960 * 1024
  local r, err = rex.block.call(terminal, "format", {
    block_id = block_id,
    format = "text",
    trim = true,
    unwrap = true,
    max_bytes = first,
  })
  if r == nil then
    return nil, err
  end

  local parts = { r.content or "" }
  local offset = #parts[1]
  local tail = false

  if r.id ~= nil and not r.eof and r.total ~= nil and r.total > limit then
    parts, tail = {}, true
    offset = r.total - limit - 1
    -- Advance past any UTF-8 continuation bytes so we start on a character.
    for _ = 1, 4 do
      local next_r
      next_r, err = rex.block.call(terminal, "blob_read", {
        block_id = block_id,
        id = r.id,
        offset = offset,
        max_bytes = chunk,
      })
      if next_r == nil then
        return nil, err
      end
      r = next_r
      if (r.data or ""):sub(1, 3) ~= "\239\191\189" then
        break
      end
      offset = offset + 1
    end
    parts[1] = r.data or ""
    offset = offset + #parts[1]
  end

  while r.id ~= nil and not r.eof do
    r, err = rex.block.call(terminal, "blob_read", {
      block_id = block_id,
      id = r.id,
      offset = offset,
      max_bytes = chunk,
    })
    if r == nil then
      return nil, err
    end
    if r.data == nil or r.data == "" then
      break
    end
    parts[#parts + 1] = r.data
    offset = offset + #r.data
  end

  local text = table.concat(parts)
  if tail then
    local newline = text:find("\n", 1, true)
    if newline ~= nil then
      text = text:sub(newline + 1)
    else
      if #text > limit then
        text = text:sub(-limit)
      end
      text = (text:gsub("^[\128-\191]+", ""))
    end
  end
  return text
end

function M.strip_escapes(line)
  -- CSI sequences (colors, cursor movement)
  line = line:gsub("\27%[[0-9;?]*[a-zA-Z]", "")
  -- OSC 8 hyperlinks: keep the target URL
  line = line:gsub("\27%]8;[^;\a\27]*;([^\a\27]*)\a", " %1 ")
  line = line:gsub("\27%]8;[^;\a\27]*;([^\a\27]*)\27\\", " %1 ")
  -- Remaining OSC sequences (titles, etc.)
  line = line:gsub("\27%][^\a\27]*\a", "")
  line = line:gsub("\27%][^\a\27]*\27\\", "")
  return line
end

local function trim_trailing_punct(s)
  return (s:gsub("[)%]}.,;:!?>]+$", ""))
end

local function is_valid_ipv4(ip)
  local a, b, c, d = ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
  if a == nil then
    return false
  end
  for _, octet in ipairs({ a, b, c, d }) do
    local n = tonumber(octet)
    if n == nil or n > 255 then
      return false
    end
  end
  return true
end

function M.url_host(url)
  local ipv6 = url:match("^%a+://(%b[])")
  if ipv6 ~= nil then
    return ipv6
  end
  return url:match("^%a+://([^/?#:]+)")
end

-- Extract URLs matching rex-fzf-url's priority rules:
--   1. Explicit http(s)/ftp/file URLs
--   2. git@host:path / ssh://git@host[:port]/path -> https://host/path
--   3. Bare www. domains                          -> http://www...
--   4. IPv4 addresses (optional port/path)        -> http://1.2.3.4...
--   5. Quoted 'owner/repo' shorthand              -> https://github.com/owner/repo
local function find_next_match(line, pos)
  local best_s, best_e, best_prio, best_url = nil, nil, nil, nil

  local function consider(s, e, prio, url)
    if s == nil or url == nil or url == "" then
      return
    end
    if best_s == nil or s < best_s or (s == best_s and prio < best_prio) then
      best_s, best_e, best_prio, best_url = s, e, prio, url
    end
  end

  -- 1. Explicit scheme URLs
  for _, scheme in ipairs({ "https://", "http://", "ftp://", "file:///", "file://" }) do
    local s, e = line:find(scheme .. "[%w%-%+%&@#/%?=%~|!:,%.;_%%%[%]]+", pos)
    if s ~= nil then
      local raw = line:sub(s, e)
      local cleaned = raw:gsub("[^%w%-%+%&@#/%?=%~|_%%%]]+$", "")
      if cleaned:sub(-1) == "]" and cleaned:find("[", 1, true) == nil then
        cleaned = cleaned:gsub("%]+$", "")
      end
      if #cleaned > #scheme then
        consider(s, s + #cleaned - 1, 1, cleaned)
      end
    end
  end

  -- 2. ssh://git@host[:port]/path and git@host:path
  local gs, ge, host, path = line:find("ssh://git@([^%s'\"`:/]+):%d+/([^%s'\"`]+)", pos)
  if gs == nil then
    gs, ge, host, path = line:find("ssh://git@([^%s'\"`:]+)[:/]([^%s'\"`]+)", pos)
  end
  if gs ~= nil then
    consider(gs, ge, 2, trim_trailing_punct("https://" .. host .. "/" .. path))
  end
  gs, ge, host, path = line:find("git@([^%s'\"`:]+)[:/]([^%s'\"`]+)", pos)
  if gs ~= nil then
    consider(gs, ge, 2, trim_trailing_punct("https://" .. host .. "/" .. path))
  end

  -- 3. Bare www. domains (skip matches preceded by domain chars)
  local ws, we = pos, nil
  while true do
    ws, we = line:find("www%.[%a][%w%-]*%.[%a][%a]+[^%s'\"`]*", ws)
    if ws == nil then
      break
    end
    local prev = ws > 1 and line:sub(ws - 1, ws - 1) or ""
    if not prev:match("[%w%.%-/]") then
      consider(ws, we, 3, trim_trailing_punct("http://" .. line:sub(ws, we)))
      break
    end
    ws = ws + 1
  end

  -- 4. IPv4 addresses (optional :port and /path)
  local is, ie = pos, nil
  while true do
    is, ie = line:find("(%d+%.%d+%.%d+%.%d+)[^%s'\"`]*", is)
    if is == nil then
      break
    end
    local raw = line:sub(is, ie)
    local ip = raw:match("^(%d+%.%d+%.%d+%.%d+)")
    local prev = is > 1 and line:sub(is - 1, is - 1) or ""
    local rest = raw:sub(#ip + 1)
    local valid_rest = rest == ""
      or rest:sub(1, 1) == ":"
      or rest:sub(1, 1) == "/"
      or rest:match("^[)%]}.,;:!?]+$")
    if not prev:match("[%w%.%-]") and is_valid_ipv4(ip) and valid_rest then
      consider(is, ie, 4, trim_trailing_punct("http://" .. raw))
      break
    end
    is = is + 1
  end

  -- 5. Quoted 'owner/repo' shorthand
  local q1s, q1e, gh1 = line:find("'([%w%-]+/[%w%.%-]+)'", pos)
  if q1s ~= nil then
    consider(q1s, q1e, 5, "https://github.com/" .. gh1)
  end
  local q2s, q2e, gh2 = line:find('"([%w%-]+/[%w%.%-]+)"', pos)
  if q2s ~= nil then
    consider(q2s, q2e, 5, "https://github.com/" .. gh2)
  end

  return best_s, best_e, best_url
end

function M.extract_urls(text, max_items)
  local limit = max_items or 2000
  local seen = {}
  local ordered = {}

  for raw in text:gmatch("[^\r\n]+") do
    local line = M.strip_escapes(raw)
    local pos = 1
    while pos <= #line do
      local s, e, url = find_next_match(line, pos)
      if s == nil then
        break
      end
      if not seen[url] then
        seen[url] = true
        ordered[#ordered + 1] = url
      end
      pos = e + 1
    end
  end

  -- Newest URLs first.
  local reversed = {}
  for i = #ordered, 1, -1 do
    reversed[#reversed + 1] = ordered[i]
    if #reversed >= limit then
      break
    end
  end
  return reversed
end

return M

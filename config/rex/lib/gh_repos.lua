-- GitHub repository listing and local TSV cache backed by `gh api`.
--
-- Fetches all accessible repos (owned, collaborator, organization member)
-- sorted by most recently pushed. Caches locally for fast fuzzy picking and
-- refreshes stale caches atomically in the background.

local util = require("util")
local ui = require("lib.ui")

local M = {}

M.ttl = 3600
M.endpoint =
  "user/repos?per_page=100&sort=pushed&affiliation=owner,collaborator,organization_member"
M.jq =
  '.[] | "\\(.full_name)\\t\\(.private)\\t\\(.description // "" | gsub("[\\\\r\\\\n\\\\t]+"; " "))"'
M.refresh_id = "__refresh_gh_repos__"

function M.cache_path(home)
  local cache_root = os.getenv("XDG_CACHE_HOME")
  if cache_root == nil or cache_root == "" then
    cache_root = home ~= "" and (home .. "/.cache") or nil
  end
  if cache_root == nil then
    return nil
  end
  return cache_root .. "/rex/gh-repos.tsv"
end

function M.parse_lines(lines)
  local repos = {}
  for _, line in ipairs(lines) do
    local full_name, is_private, description = line:match("^([^\t]+)\t([^\t]*)\t(.*)$")
    if full_name ~= nil and full_name ~= "" then
      repos[#repos + 1] = {
        full_name = full_name,
        private = is_private == "true",
        description = util.trim(description or ""),
      }
    end
  end
  return repos
end

function M.read_cache(path)
  if path == nil then
    return nil, nil
  end
  local f = io.open(path, "r")
  if f == nil then
    return nil, nil
  end
  local fetched_at = nil
  local lines = {}
  local first = true
  for line in f:lines() do
    if first then
      first = false
      local ts = line:match("^# fetched_at=(%d+)$")
      if ts ~= nil then
        fetched_at = tonumber(ts)
      elseif line ~= "" then
        lines[#lines + 1] = line
      end
    elseif line ~= "" then
      lines[#lines + 1] = line
    end
  end
  f:close()
  return M.parse_lines(lines), fetched_at
end

local function ensure_cache_parent(path, home)
  local parent = path:match("^(.*)/[^/]+$")
  if parent ~= nil then
    util.mkdir_p(parent, home)
  end
end

function M.write_cache(path, raw_stdout, home)
  if path == nil then
    return
  end
  ensure_cache_parent(path, home)
  local tmp = path .. ".tmp"
  local f = io.open(tmp, "w")
  if f == nil then
    return
  end
  f:write("# fetched_at=", tostring(os.time()), "\n")
  f:write(raw_stdout or "")
  if raw_stdout ~= nil and raw_stdout ~= "" and raw_stdout:sub(-1) ~= "\n" then
    f:write("\n")
  end
  f:close()
  os.rename(tmp, path)
end

function M.fetch(home, path)
  local gh_bin = util.resolve_executable("gh", home)
  local res, err = rex.exec(
    { gh_bin, "api", M.endpoint, "--paginate", "--jq", M.jq },
    { timeout = 30, env = { GH_PAGER = "cat" } }
  )
  if res == nil or not res.ok or res.stdout == nil then
    return nil, err or (res and res.stderr) or "gh api failed"
  end
  M.write_cache(path, res.stdout, home)
  local lines = {}
  for line in res.stdout:gmatch("[^\r\n]+") do
    lines[#lines + 1] = line
  end
  return M.parse_lines(lines), nil
end

function M.refresh_async(home, path)
  if path == nil then
    return
  end
  ensure_cache_parent(path, home)
  local gh_bin = util.resolve_executable("gh", home)
  local script =
    'tmp="$4.tmp"; { printf "# fetched_at=%s\\n" "$5"; GH_PAGER=cat "$1" api "$2" --paginate --jq "$3"; } > "$tmp" 2>/dev/null && mv "$tmp" "$4" || rm -f "$tmp"'
  rex.exec.start({
    "/bin/sh",
    "-c",
    script,
    "rex-gh-refresh",
    gh_bin,
    M.endpoint,
    M.jq,
    path,
    tostring(os.time()),
  })
end

function M.prompt(home, root, force_refresh)
  local cache_path = M.cache_path(home)
  local repos, fetched_at = nil, nil
  if not force_refresh then
    repos, fetched_at = M.read_cache(cache_path)
  end

  if repos == nil then
    local fetched, fetch_err = M.fetch(home, cache_path)
    if fetched ~= nil then
      repos = fetched
    else
      rex.log("warn", "clone_repo: could not list gh repos: " .. tostring(fetch_err))
    end
  elseif fetched_at == nil or (os.time() - fetched_at) > M.ttl then
    M.refresh_async(home, cache_path)
  end

  -- Fall back to plain text input when gh is unavailable/unauthenticated.
  if repos == nil or #repos == 0 then
    return ui.input({
      title = "Clone repository",
      placeholder = "owner/repo, gh:owner/repo, or git URL (optional: ' target-dir')",
      confirm = "Clone",
    }, "clone prompt")
  end

  local existing = util.list_dir_set(root, home)
  while true do
    local items = {}
    local max_repos = 1999
    for i, repo in ipairs(repos) do
      if i > max_repos then
        break
      end
      local folder = repo.full_name:match("([^/]+)$") or repo.full_name
      local visibility = repo.private and "private" or "public"
      items[#items + 1] = {
        id = repo.full_name,
        title = repo.full_name,
        subtitle = repo.description ~= "" and repo.description or nil,
        icon = "branch",
        detail = existing[folder] and (visibility .. " · cloned") or visibility,
      }
    end
    items[#items + 1] = {
      id = M.refresh_id,
      title = "Refresh GitHub repos",
      subtitle = "Re-fetch accessible repos via gh",
      icon = "gear",
      detail = "gh",
    }

    local answer = ui.pick({
      title = "Clone repository",
      placeholder = "Search your GitHub repos, or paste URL / owner/repo",
      confirm = "Clone",
      allow_other = true,
      items = items,
    }, "clone picker")
    if answer == nil then
      return nil
    end
    if answer == M.refresh_id then
      local refreshed, refresh_err = M.fetch(home, cache_path)
      if refreshed == nil then
        error("Could not refresh GitHub repos: " .. tostring(refresh_err), 0)
      end
      repos = refreshed
    else
      return ui.value(answer)
    end
  end
end

return M

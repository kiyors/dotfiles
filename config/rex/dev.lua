-- Developer ergonomics built on native Rex terminal APIs:
--   - open_port             (Ctrl+A o)       list listening TCP ports & open localhost
--   - focus_program_status  (Ctrl+A a)       jump to blocked/working/errored panes
--   - git_new_branch        (Ctrl+A Shift+B) prompt and run `git switch -c <branch>`

local ui = require("lib.ui")

local terminal = "com.superlogical.terminal"

local state_rank = {
  blocked = 1,
  error = 2,
  working = 3,
  done = 4,
  idle = 5,
}

local function iter_session_blocks(view)
  local blocks = {}
  for _, window in ipairs(view.windows or {}) do
    local win_label = window.label or window.window_id or "tab"
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id ~= nil then
          blocks[#blocks + 1] = {
            block_id = block.block_id,
            block_label = block.label or block.block_id,
            window_id = window.window_id,
            window_label = win_label,
          }
        end
      end
    end
  end
  return blocks
end

local function process_label(proc)
  if proc == nil then
    return "unknown"
  end
  if proc.script ~= nil and proc.script ~= "" then
    return proc.script:match("([^/]+)$") or proc.script
  end
  if proc.argv0 ~= nil and proc.argv0 ~= "" then
    return proc.argv0
  end
  return proc.name or "unknown"
end

local function format_port_host(addr)
  if addr == nil or addr == "" then
    return "localhost"
  end
  if addr:find(":", 1, true) ~= nil then
    return "[" .. addr .. "]"
  end
  return addr
end

local function open_localhost_port(port)
  rex.client.queue("client.url.open", { url = "http://localhost:" .. tostring(port) })
  return { port = port }
end

rex.action({
  name = "open_port",
  title = "Open Listening Port in Browser",
  description = "Pick a TCP port listening in the current session and open it on localhost (auto-forwarded on remote servers).",
  category = "Panes",
  keywords = "port server localhost dev vite astro next open browser",
  args = {
    port = "integer?",
  },
  run = function(ctx, args)
    local requested = args and args.port or nil
    if requested ~= nil then
      if requested < 1 or requested > 65535 then
        error("Port must be between 1 and 65535", 0)
      end
      return open_localhost_port(requested)
    end

    local view, view_err = rex.session.view({ session_id = ctx.session_id })
    if view == nil then
      error(view_err, 0)
    end

    local by_port = {}
    local ordered = {}
    for _, block in ipairs(iter_session_blocks(view)) do
      local res = rex.block.call(terminal, "ports", {
        session_id = ctx.session_id,
        block_id = block.block_id,
      })
      if res ~= nil and res.ports ~= nil then
        local procs = {}
        for _, proc in ipairs(res.processes or {}) do
          procs[proc.pid] = proc
        end
        for _, entry in ipairs(res.ports) do
          if entry.protocol == "tcp" and entry.port ~= nil and entry.port > 0 then
            if by_port[entry.port] == nil then
              local proc = entry.pid ~= nil and procs[entry.pid] or nil
              local item = {
                port = entry.port,
                address = entry.address,
                process = process_label(proc),
                tab = block.window_label,
              }
              by_port[entry.port] = item
              ordered[#ordered + 1] = item
            end
          end
        end
      end
    end

    if #ordered == 0 then
      error("No listening TCP ports found in this session", 0)
    end

    table.sort(ordered, function(a, b)
      return a.port < b.port
    end)

    local items = {}
    for _, entry in ipairs(ordered) do
      items[#items + 1] = {
        id = tostring(entry.port),
        title = ":" .. tostring(entry.port) .. " — " .. entry.process,
        subtitle = format_port_host(entry.address) .. ":" .. tostring(entry.port),
        icon = "globe",
        detail = entry.tab,
      }
    end

    local picked = ui.pick({
      title = "Open listening port",
      placeholder = "Filter ports or processes",
      confirm = "Open",
      items = items,
    }, "port picker")
    if picked == nil then
      return nil
    end
    return open_localhost_port(tonumber(picked))
  end,
})

local function best_status_record(records)
  local best = nil
  local best_rank = 99
  for _, rec in ipairs(records or {}) do
    local rank = state_rank[rec.state] or state_rank.idle
    if rank < best_rank then
      best = rec
      best_rank = rank
    end
  end
  return best, best_rank
end

rex.action({
  name = "focus_program_status",
  title = "Jump to Active / Blocked Pane",
  description = "Pick a pane reporting working, blocked, error, or done status via OSC 7501.",
  category = "Sessions",
  keywords = "status blocked waiting working agent claude codex build jump focus",
  run = function()
    local session_list, list_err = rex.call("session.list")
    if session_list == nil then
      error(list_err, 0)
    end

    local entries = {}
    for _, s in ipairs(session_list.sessions or {}) do
      if s.session_id ~= nil then
        local view = rex.session.view({ session_id = s.session_id })
        if view ~= nil then
          local session_label = s.label or s.session_id
          for _, block in ipairs(iter_session_blocks(view)) do
            local res = rex.block.call(terminal, "program_status", {
              session_id = s.session_id,
              block_id = block.block_id,
            })
            if res ~= nil and res.records ~= nil and #res.records > 0 then
              local rec, rank = best_status_record(res.records)
              if rec ~= nil and rec.state ~= "idle" then
                local detail = rec.state
                if rec.state == "blocked" and rec.kind ~= nil and rec.kind ~= "" then
                  detail = detail .. " · " .. rec.kind
                elseif rec.progress ~= nil then
                  detail = detail .. " · " .. tostring(rec.progress) .. "%"
                end
                local app = rec.effective_app or rec.app or block.block_label
                local subtitle = rec.msg or rec.title or (session_label .. " / " .. block.window_label)
                entries[#entries + 1] = {
                  rank = rank,
                  session_id = s.session_id,
                  window_id = block.window_id,
                  block_id = block.block_id,
                  id = s.session_id .. ":" .. block.block_id,
                  title = app .. " — " .. session_label .. " / " .. block.window_label,
                  subtitle = subtitle,
                  detail = detail,
                  icon = rec.state == "blocked" and "star" or "terminal",
                }
              end
            end
          end
        end
      end
    end

    if #entries == 0 then
      error("No panes reporting active, blocked, error, or done status", 0)
    end

    table.sort(entries, function(a, b)
      if a.rank ~= b.rank then
        return a.rank < b.rank
      end
      return a.title < b.title
    end)

    local by_id = {}
    local items = {}
    for _, entry in ipairs(entries) do
      by_id[entry.id] = entry
      items[#items + 1] = {
        id = entry.id,
        title = entry.title,
        subtitle = entry.subtitle,
        detail = entry.detail,
        icon = entry.icon,
      }
    end

    local picked = ui.pick({
      title = "Jump to program status",
      placeholder = "Filter blocked / working panes",
      confirm = "Focus",
      items = items,
    }, "program status picker")
    if picked == nil then
      return nil
    end

    local target = by_id[picked]
    if target == nil then
      return nil
    end
    rex.client.queue("session.select", {
      session_id = target.session_id,
      window_id = target.window_id,
    })
    rex.session.focus_block({
      session_id = target.session_id,
      block_id = target.block_id,
    })
    return { session_id = target.session_id, block_id = target.block_id }
  end,
})

rex.action({
  name = "git_new_branch",
  title = "Git: New Branch…",
  description = "Prompt for a branch name and type `git switch -c <branch>` into the focused terminal.",
  category = "Panes",
  keywords = "git branch switch create checkout",
  args = {
    name = "string?",
  },
  run = function(ctx, args)
    if ctx.block_id == nil then
      error("No focused pane", 0)
    end

    local name = args and args.name or nil
    if name == nil or name == "" then
      name = ui.input({
        title = "New git branch",
        placeholder = "feat/my-branch",
        confirm = "Create branch",
      }, "branch prompt")
      if name == nil then
        return nil
      end
    end

    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then
      return nil
    end
    if name:sub(1, 1) == "-" or name:find("[%s%c]") ~= nil then
      error("Invalid branch name: " .. name, 0)
    end

    local _, err = rex.block.call(terminal, "write", {
      block_id = ctx.block_id,
      data = "git switch -c " .. name .. "\r",
    })
    if err ~= nil then
      error("Could not write to terminal: " .. tostring(err), 0)
    end
    return { branch = name }
  end,
})

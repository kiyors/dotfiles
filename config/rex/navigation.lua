-- Foreground-aware Ctrl+h/j/k/l pane navigation.
--
-- Passes Ctrl+h/j/k/l through when the terminal is on the alternate screen
-- (full-screen TUIs such as nvim, fzf popups, yazi, lazygit, tmux) or when an
-- inline interactive TUI is the foreground process; otherwise focuses the
-- nearest Rex pane in that direction.

local terminal = "com.superlogical.terminal"

local passthrough_apps = {
  nvim = true,
  vim = true,
  vi = true,
  tmux = true,
  fzf = true,
  yazi = true,
  lazygit = true,
}

local function should_passthrough(ctx)
  if ctx.block_id == nil then
    return false
  end

  local modes = rex.block.call(terminal, "modes", {
    block_id = ctx.block_id,
  })
  if modes ~= nil and modes.screen == "alternate" then
    return true
  end

  local proc = rex.block.call(terminal, "process", {
    block_id = ctx.block_id,
  })
  local fg = proc and proc.foreground and proc.foreground.name or ""
  return passthrough_apps[fg] == true
end

for key, dir in pairs({
  ["ctrl+h"] = "left",
  ["ctrl+j"] = "down",
  ["ctrl+k"] = "up",
  ["ctrl+l"] = "right",
}) do
  rex.bind(key, function(ctx)
    if should_passthrough(ctx) then
      return false
    end
    rex.session.focus_direction({
      session_id = ctx.session_id,
      direction = dir,
    })
    return true
  end)
end

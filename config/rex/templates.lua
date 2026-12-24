-- Session layout templates (ported from config/tmux/templates/).

local util = require("util")
local ui = require("lib.ui")

local templates = {
  {
    id = "code",
    title = "Code",
    subtitle = "main, nvim, git (lazygit), ai (opencode), term",
    icon = "code",
    windows = function(cwd, home)
      return {
        { label = "main", layout = util.shell_block(cwd) },
        { label = "nvim", layout = util.shell_block(cwd, { "nvim" }, home) },
        { label = "git", layout = util.shell_block(cwd, { "lazygit" }, home) },
        { label = "ai", layout = util.shell_block(cwd, { "opencode" }, home) },
        { label = "term", layout = util.shell_block(cwd) },
      }
    end,
  },
  {
    id = "simple",
    title = "Simple",
    subtitle = "main, secondary",
    windows = function(cwd)
      return {
        { label = "main", layout = util.shell_block(cwd) },
        { label = "secondary", layout = util.shell_block(cwd) },
      }
    end,
  },
}

rex.action({
  name = "new_template_session",
  title = "New Session from Template",
  description = "Create a Rex session in the active directory using a layout template.",
  category = "Sessions",
  keywords = "template layout tmuxinator code simple session create",
  args = {
    template = "string?",
  },
  run = function(ctx, args)
    local home = os.getenv("HOME") or ""
    local cwd = util.active_block_cwd(ctx, home)
    local items = {}
    local by_id = {}
    for _, tmpl in ipairs(templates) do
      items[#items + 1] = {
        id = tmpl.id,
        title = tmpl.title,
        subtitle = tmpl.subtitle,
        icon = tmpl.icon or "terminal",
      }
      by_id[tmpl.id] = tmpl
    end

    local picked = args and args.template or nil
    if picked == nil or picked == "" then
      picked = ui.pick({
        title = "New Session from Template",
        placeholder = "Filter templates",
        confirm = "Create",
        items = items,
      }, "template picker")
      if picked == nil then
        return nil
      end
    end
    local tmpl = by_id[picked]
    if tmpl == nil then
      error("Unknown template: " .. tostring(picked), 0)
    end

    local label = util.label_for_path(cwd or home, home)
    return util.select_or_create_session(label, cwd, tmpl.windows(cwd, home))
  end,
})

return {
  windows_for = function(id, cwd, home)
    for _, tmpl in ipairs(templates) do
      if tmpl.id == id then
        return tmpl.windows(cwd, home)
      end
    end
    return nil
  end,
}

-- Native URL picker using rex.ui.pick (replaces devert/rex-fzf-url).
--
-- Keybindings:
--   Cmd+Y       Pick a URL and open it immediately (Enter)
--   Ctrl+A y    Pick a URL and copy it to the clipboard (Enter)
--
-- Running "Find URLs in Pane" (pick_url) from the command palette without a
-- mode argument enables multi-select (Cmd+Return) and asks whether to open or
-- copy the selected URLs.

local util = require("util")
local ui = require("lib.ui")
local extractor = require("lib.url_extract")

local max_scrollback = 512 * 1024
local max_items = 2000

local function copy_to_clipboard(text)
  local home = os.getenv("HOME") or ""
  local candidates = {
    { "pbcopy" },
  }
  if os.getenv("WAYLAND_DISPLAY") ~= nil and os.getenv("WAYLAND_DISPLAY") ~= "" then
    candidates[#candidates + 1] = { "wl-copy" }
  end
  if os.getenv("DISPLAY") ~= nil and os.getenv("DISPLAY") ~= "" then
    candidates[#candidates + 1] = { "xclip", "-selection", "clipboard" }
    candidates[#candidates + 1] = { "xsel", "--clipboard", "--input" }
  end

  for _, entry in ipairs(candidates) do
    local bin = util.resolve_executable(entry[1], home)
    if bin:sub(1, 1) == "/" then
      local cmd = { bin }
      for i = 2, #entry do
        cmd[i] = entry[i]
      end
      local res, err = rex.exec(cmd, { stdin = text, timeout = 5 })
      if res ~= nil and res.ok then
        return true
      end
      return false, err or (res and res.stderr) or "clipboard command failed"
    end
  end

  return false, "no clipboard tool found (pbcopy/wl-copy/xclip/xsel)"
end

rex.action({
  name = "pick_url",
  title = "Find URLs in Pane",
  description = "Pick URL(s) from the focused pane's scrollback and open or copy them.",
  category = "Panes",
  keywords = "url link browser open copy pane scrollback screen",
  args = {
    mode = "string?",
    multiple = "boolean?",
  },
  run = function(ctx, args)
    if ctx.block_id == nil then
      error("No focused pane", 0)
    end

    local mode = args and args.mode or nil
    if mode ~= nil and mode ~= "open" and mode ~= "copy" then
      error("mode must be 'open' or 'copy'", 0)
    end
    local multiple = args and args.multiple
    if multiple == nil then
      multiple = mode == nil
    end

    local text, err = extractor.read_scrollback(ctx.block_id, max_scrollback)
    if text == nil then
      error("Could not read scrollback: " .. tostring(err), 0)
    end

    local urls = extractor.extract_urls(text, max_items)
    if #urls == 0 then
      error("No URLs found in scrollback", 0)
    end

    local items = {}
    for _, url in ipairs(urls) do
      items[#items + 1] = {
        id = url,
        title = url,
        detail = extractor.url_host(url),
        icon = "link",
      }
    end

    local title = "Find URLs in Pane"
    local confirm = "Continue"
    if mode == "open" then
      title = "Open URL"
      confirm = "Open"
    elseif mode == "copy" then
      title = "Copy URL"
      confirm = "Copy"
    end

    local placeholder = multiple and "Filter URLs (Cmd+Return to confirm)" or "Filter URLs"
    local picked = ui.pick({
      title = title,
      placeholder = placeholder,
      confirm = confirm,
      multiple = multiple,
      items = items,
    }, "URL picker")
    if picked == nil then
      return nil
    end

    local selected = multiple and picked or { picked }
    if #selected == 0 then
      return nil
    end

    if mode == nil then
      local chosen_mode = ui.pick({
        title = #selected == 1 and "URL action" or ("Action for " .. #selected .. " URLs"),
        confirm = "Run",
        items = {
          { id = "open", title = "Open in browser", icon = "globe" },
          { id = "copy", title = "Copy to clipboard", icon = "document" },
        },
      }, "URL action picker")
      if chosen_mode == nil then
        return nil
      end
      mode = chosen_mode
    end

    if mode == "copy" then
      local ok, copy_err = copy_to_clipboard(table.concat(selected, "\n"))
      if not ok then
        error("Could not copy URL: " .. tostring(copy_err), 0)
      end
      return { copied = #selected }
    end

    for _, url in ipairs(selected) do
      rex.client.queue("client.url.open", { url = url })
    end
    return { opened = #selected }
  end,
})

rex.bind("cmd+y", "pick_url", { mode = "open" })
rex.bind("ctrl+a>y", "pick_url", { mode = "copy" })

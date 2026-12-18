-- Custom actions.
--
-- Actions defined here appear in the command palette and can be bound to keys
-- or run with `rex do <name>`. They run on the server that loaded this file.

rex.action({
  name = "open_dotfiles",
  title = "Open Dotfiles",
  description = "Open a new tab in ~/dotfiles.",
  category = "Personal",
  keywords = "dotfiles nix config repository",
  run = function()
    local home = os.getenv("HOME")
    local window, err = rex.session.new_window({
      window_label = "Dotfiles",
      layout = rex.layout.block({
        flavor = "com.superlogical.terminal.shell",
        options = { cwd = home .. "/dotfiles" },
      }),
    })
    if err ~= nil then
      error(err, 0)
    end
    return { window_id = window.window_id }
  end,
})

-- Minimize the focused floating pane, or restore a hidden one.
--
-- Adapted from omerxx's tmux_minimize_restore, using rex.ui.pick instead of
-- an external fzf popup. Tiled panes are never minimized. With several hidden
-- floats, a picker asks which layer to restore; one is restored directly.
rex.action({
  name = "float_minimize_restore",
  title = "Minimize or Restore Floating Pane",
  description = "Minimize the focused float, or restore a minimized one.",
  category = "Panes",
  keywords = "float floating minimize restore scratchpad",
  run = function(ctx)
    local view, view_err = rex.session.view({ session_id = ctx.session_id })
    if view == nil then
      error(view_err, 0)
    end

    local window
    for _, candidate in ipairs(view.windows or {}) do
      if ctx.block_id == nil then
        if candidate.window_id == view.active_window_id then
          window = candidate
        end
      else
        for _, layer in ipairs(candidate.layers or {}) do
          for _, block in ipairs(layer.blocks or {}) do
            if block.block_id == ctx.block_id then
              window = candidate
            end
          end
        end
      end
      if window ~= nil then
        break
      end
    end
    if window == nil then
      error("The source pane is no longer in a tab", 0)
    end

    local focused = ctx.block_id or window.focused_block_id
    local hidden = {}
    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "floating" then
        if layer.state == "minimized" then
          hidden[#hidden + 1] = layer
        elseif focused ~= nil then
          for _, block in ipairs(layer.blocks or {}) do
            if block.block_id == focused then
              local result, set_err = rex.session.set_layer_state({
                session_id = ctx.session_id,
                layer_id = layer.layer_id,
                state = "minimized",
              })
              if result == nil then
                error(set_err, 0)
              end
              return result
            end
          end
        end
      end
    end
    if #hidden == 0 then
      return nil
    end

    local layer = hidden[1]
    if #hidden > 1 then
      local items = {}
      for index, candidate in ipairs(hidden) do
        local labels = {}
        for _, block in ipairs(candidate.blocks or {}) do
          labels[#labels + 1] = (block.label or block.block_id):gsub("%c", " ")
        end
        local title = table.concat(labels, " | ")
        if title == "" then
          title = candidate.layer_id
        end
        items[#items + 1] = {
          id = candidate.layer_id,
          title = title,
          subtitle = "Minimized floating pane " .. index,
        }
      end

      local layer_id, why = rex.ui.pick({
        title = "Restore floating pane",
        items = items,
      })
      if layer_id == nil then
        if why == "cancelled" or why == "timeout" then
          return nil
        end
        error("float picker: " .. tostring(why), 0)
      end

      layer = nil
      for _, candidate in ipairs(hidden) do
        if candidate.layer_id == layer_id then
          layer = candidate
        end
      end
      if layer == nil then
        error("Rex returned an unknown floating layer", 0)
      end
    end

    local result, restore_err = rex.session.set_layer_state({
      session_id = ctx.session_id,
      layer_id = layer.layer_id,
      state = "normal",
      focus = true,
    })
    if result == nil then
      error(restore_err, 0)
    end
    return result
  end,
})

-- Keyboard shortcuts.
--
-- Rex's defaults are already complete; this file adds a Ctrl+A layer with a
-- familiar subset of tmux's keymap. It uses native Rex actions, not tmux.
-- The deliberate differences are resize on r (tmux uses r to rename the
-- session), balance on Space (tmux cycles layouts), and float minimize/restore
-- on m. Set ctrl_a_layer to false to leave only the native shortcuts from the
-- client; resize-mode bindings stay declared but cannot be reached without the
-- Ctrl+A, r binding above them.

local ctrl_a_layer = true

if ctrl_a_layer then
  -- Press the prefix twice to send one Ctrl+A to the focused terminal.
  rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

  -- Splits: v is side by side, h is top and bottom.
  rex.bind("ctrl+a>v", "pane.split", { direction = "right" })
  rex.bind("ctrl+a>h", "pane.split", { direction = "down" })

  -- Pane navigation, layout, and floating panes.
  rex.bind("ctrl+a>z", "pane.zoom")
  rex.bind("ctrl+a>space", "pane.balance")
  rex.bind("ctrl+a>f", "pane.float")
  rex.bind("ctrl+a>shift+f", "pane.new_floating")
  rex.bind("ctrl+a>m", "float_minimize_restore")
  rex.bind("ctrl+a>r", "client.mode.enter", { name = "resize" })
  rex.bind("ctrl+a>b", "pane.move_to_new_tab")

  -- Copy mode and paste, using Rex's native vi-style copy mode.
  rex.bind("ctrl+a>[", "pane.copy_mode.enter")
  rex.bind("ctrl+a>]", "pane.paste")

  -- Tabs and sessions.
  rex.bind("ctrl+a>c", "client.tab.new")
  rex.bind("ctrl+a>n", "client.tab.next")
  rex.bind("ctrl+a>p", "client.tab.previous")
  rex.bind("ctrl+a>,", "client.tab.rename")
  rex.bind("ctrl+a>s", "session.switch")
  rex.bind("ctrl+a>u", "session.undo_close")
  rex.bind("ctrl+a>q", "client.quick_terminal.toggle")

  for i = 1, 9 do
    rex.bind("ctrl+a>" .. i, "client.tab.goto", { index = i })
  end

  -- tmux's Alt+number window switching.
  for i = 1, 9 do
    rex.bind("alt+" .. i, "client.tab.goto", { index = i })
  end

  -- Configuration reload.
  rex.bind("ctrl+a>ctrl+r", "client.config.reload")
  rex.bind("ctrl+a>shift+r", "client.config.reload")
end

rex.unbind("cmd+d")
rex.unbind("cmd+f")
rex.bind("alt+s", "session.switch")
rex.bind("alt+f", "find_session")
rex.bind("ctrl+q", "client.tab.close")
rex.bind("cmd+p", "client.palette.toggle")
rex.bind("cmd+o", "pane.go_to")

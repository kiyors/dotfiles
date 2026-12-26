-- Keyboard shortcuts.
--
-- Rex's defaults are already complete; this file adds a leader layer on top of
-- them using native Rex actions (not tmux). The deliberate differences from
-- tmux are resize on r (tmux uses r to rename the session), balance on Space
-- (tmux cycles layouts), and float minimize/restore on m.

local leader = "ctrl+a"

-- Press the leader twice to send it to the focused terminal.
rex.bind(leader .. ">" .. leader, "pane.send_key", { key = leader })

-- Splits: v is side by side, h is top and bottom.
rex.bind(leader .. ">v", "pane.split", { direction = "right" })
rex.bind(leader .. ">h", "pane.split", { direction = "down" })

-- Pane navigation, layout, and floating panes.
rex.bind(leader .. ">z", "pane.zoom")
rex.bind(leader .. ">space", "pane.balance")
rex.bind(leader .. ">f", "pane.float")
rex.bind(leader .. ">shift+f", "pane.new_floating")
rex.bind(leader .. ">m", "float_minimize_restore")
rex.bind(leader .. ">r", "client.mode.enter", { name = "resize" })
rex.bind(leader .. ">b", "pane.move_to_new_tab")

-- Copy mode and paste, using Rex's native vi-style copy mode.
rex.bind(leader .. ">[", "pane.copy_mode.enter")
rex.bind(leader .. ">]", "pane.paste")

-- Tabs and sessions.
rex.bind(leader .. ">c", "client.tab.new")
rex.bind(leader .. ">n", "client.tab.next")
rex.bind(leader .. ">p", "client.tab.previous")
rex.bind(leader .. ">,", "client.tab.rename")
rex.bind(leader .. ">shift+x", "client.tab.close_others")
rex.bind(leader .. ">s", "session.switch")
rex.bind(leader .. ">shift+s", "session.rename")
rex.bind(leader .. ">u", "session.undo_close")
rex.bind(leader .. ">q", "client.quick_terminal.toggle")

for i = 1, 9 do
  rex.bind(leader .. ">" .. i, "client.tab.goto", { index = i })
end

-- tmux's Alt+number window switching.
for i = 1, 9 do
  rex.bind("alt+" .. i, "client.tab.goto", { index = i })
end

-- Instant pane resizing (tmux's Alt+h/j/k/l) and pane moving (Ctrl+Alt+h/j/k/l).
for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("alt+" .. key, "pane.resize", { direction = dir })
  rex.bind("ctrl+alt+" .. key, "pane.move", { direction = dir })
end

-- Git repo root session jump (replaces tmux `sesh connect --root`).
rex.bind(leader .. ">g", "open_repo_root_session")
rex.bind(leader .. ">shift+b", "git_new_branch")
rex.bind(leader .. ">t", "new_template_session")
rex.bind(leader .. ">o", "open_port")
rex.bind(leader .. ">a", "focus_program_status")

-- Configuration reload.
rex.bind(leader .. ">ctrl+r", "client.config.reload")
rex.bind(leader .. ">shift+r", "client.config.reload")

rex.unbind("cmd+d")
rex.unbind("cmd+f")
rex.bind("alt+i", "pane.insert_path")
rex.bind("cmd+i", "pane.insert_path")
rex.bind("alt+s", "session.switch")
rex.bind("alt+[", "session.previous")
rex.bind("alt+]", "session.next")
rex.bind("alt+f", "find_session")
rex.bind("alt+n", "new_workspace")
rex.bind("ctrl+q", "client.tab.close")
rex.bind("cmd+p", "client.palette.toggle")
rex.bind("cmd+o", "pane.go_to")

-- Modal key tables.
--
-- Enter resize mode with Ctrl+A, r (bound in keys.lua). While the mode is
-- active, the arrow keys or h/j/k/l resize the focused pane and Shift makes a
-- bigger step. Zero balances the splits, and Escape or q leaves the mode.

rex.mode("resize", { exclusive = true })

rex.bind("resize/left", "pane.resize", { direction = "left" })
rex.bind("resize/right", "pane.resize", { direction = "right" })
rex.bind("resize/up", "pane.resize", { direction = "up" })
rex.bind("resize/down", "pane.resize", { direction = "down" })

rex.bind("resize/shift+left", "pane.resize", {
  direction = "left",
  amount = 15,
})
rex.bind("resize/shift+right", "pane.resize", {
  direction = "right",
  amount = 15,
})
rex.bind("resize/shift+up", "pane.resize", {
  direction = "up",
  amount = 15,
})
rex.bind("resize/shift+down", "pane.resize", {
  direction = "down",
  amount = 15,
})

-- Vim-style equivalents for the same four directions.
rex.bind("resize/h", "pane.resize", { direction = "left" })
rex.bind("resize/j", "pane.resize", { direction = "down" })
rex.bind("resize/k", "pane.resize", { direction = "up" })
rex.bind("resize/l", "pane.resize", { direction = "right" })

rex.bind("resize/shift+h", "pane.resize", {
  direction = "left",
  amount = 15,
})
rex.bind("resize/shift+j", "pane.resize", {
  direction = "down",
  amount = 15,
})
rex.bind("resize/shift+k", "pane.resize", {
  direction = "up",
  amount = 15,
})
rex.bind("resize/shift+l", "pane.resize", {
  direction = "right",
  amount = 15,
})

rex.bind("resize/0", "pane.balance")
rex.bind("resize/escape", "client.mode.exit")
rex.bind("resize/q", "client.mode.exit")

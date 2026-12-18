-- Modal key tables.
--
-- Enter resize mode with Ctrl+A, r (bound in keys.lua). While the mode is
-- active, the arrow keys or h/j/k/l resize the focused pane and Shift makes a
-- bigger step. Zero balances the splits, and Escape or q leaves the mode.

rex.mode("resize", { exclusive = true })

for key, direction in pairs({
  left = "left",
  right = "right",
  up = "up",
  down = "down",
  h = "left",
  j = "down",
  k = "up",
  l = "right",
}) do
  rex.bind("resize/" .. key, "pane.resize", { direction = direction })
  rex.bind("resize/shift+" .. key, "pane.resize", {
    direction = direction,
    amount = 15,
  })
end

rex.bind("resize/0", "pane.balance")
rex.bind("resize/escape", "client.mode.exit")
rex.bind("resize/q", "client.mode.exit")

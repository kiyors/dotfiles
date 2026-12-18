-- URL picker powered by devert/rex-fzf-url.
--
-- Bound to Cmd+Y (replaces the client's default Quick Look binding).
-- Inside the fzf popup: Enter opens the selected URL(s), Ctrl-Y copies them,
-- and Tab selects multiple URLs.
require("plugins.rex-fzf-url").setup({
  key = "cmd+y",
  fzf_options = "--color=bg+:#313244,bg:#1E1E2E,spinner:#F5E0DC,hl:#F38BA8,fg:#CDD6F4,header:#F38BA8,info:#CBA6F7,pointer:#F5E0DC,marker:#B4BEFE,fg+:#CDD6F4,prompt:#CBA6F7,hl+:#F38BA8,selected-bg:#45475A,border:#6C7086,label:#CDD6F4",
})

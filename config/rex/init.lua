-- Rex configuration entry point.
--
-- The source of truth is ~/dotfiles/config/rex/. home/rex.nix links each Lua
-- file into ~/.config/rex/, where the Rex server reads init.lua.
--
-- Rex has no default init.lua: the stock shortcuts live in the client. These
-- files only describe changes on top of those defaults. See defaults.md for
-- the stock keymap.
--
-- After editing:
--   rex config check
--   rex config reload

require("resume")
require("hosts")
require("modes")
require("actions")
require("sessions")
require("templates")
require("projects")
require("dev")
require("url")
require("navigation")
require("keys")

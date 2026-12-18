# Rex stock keyboard shortcuts

Rex has no default `init.lua`: when no configuration file exists, these
shortcuts come from the client itself. This file is a local snapshot of
that stock keymap, extracted from the Rex 1.0.1 action reference, so
`config/rex` does not start from a blank page.

The active configuration in this directory only lists changes and
additions. Rex merges the three layers in this order, lowest priority
first:

1. these client defaults;
2. bindings from `init.lua` and the files it requires;
3. shortcuts changed in the Rex app itself.

Check the merged result with `rex keymap` rather than assuming this
snapshot matches the client version you run.

## Client and tabs

| Shortcut | Action | Command |
| --- | --- | --- |
| `shift+cmd+n` | New Window | `client.window.new` |
| `shift+cmd+w` | Close Window | `client.window.close` |
| `ctrl+cmd+f` | Toggle Full Screen | `client.window.fullscreen.toggle` |
| `cmd+w` | Close | `client.close` |
| `shift+cmd+p` | Command Palette… | `client.palette.toggle` |
| `cmd+,` | Settings… | `client.settings` |
| `shift+cmd+,` | Rex Diagnostics | `client.diagnostics` |
| `shift+cmd+u` | Install Update | `client.update.accept` |
| `alt+shift+cmd+u` | Relaunch when Idle | `client.update.accept_when_idle` |
| `shift+cmd+.` | Dismiss Notice | `client.notice.dismiss` |
| `cmd+t` | New Tab | `client.tab.new` |
| `alt+cmd+w` | Close Tab | `client.tab.close` |
| `ctrl+tab`, `shift+cmd+]` | Show Next Tab | `client.tab.next` |
| `ctrl+shift+tab`, `shift+cmd+[` | Show Previous Tab | `client.tab.previous` |
| `cmd+[Digit1]`, `cmd+[Digit2]`, `cmd+[Digit3]`, `cmd+[Digit4]`, `cmd+[Digit5]`, `cmd+[Digit6]`, `cmd+[Digit7]`, `cmd+[Digit8]`, `cmd+[Digit9]` | Go to Tab | `client.tab.goto` |
| `ctrl+shift+up` | Move Tab Backward | `client.tab.move.backward` |
| `ctrl+shift+down` | Move Tab Forward | `client.tab.move.forward` |
| `alt+cmd+u` | Mark as Unread | `client.tab.unread` |
| `alt+cmd+[` | Navigate Back | `client.navigate.back` |
| `alt+cmd+]` | Navigate Forward | `client.navigate.forward` |
| `cmd+up` | Jump to Previous Prompt | `client.prompt.previous` |
| `cmd+down` | Jump to Next Prompt | `client.prompt.next` |
| `cmd+pageup` | Scroll Page Up | `client.scroll.page_up` |
| `cmd+pagedown` | Scroll Page Down | `client.scroll.page_down` |
| `cmd+home` | Scroll to Top | `client.scroll.top` |
| `cmd+end` | Scroll to Bottom | `client.scroll.bottom` |
| `cmd+y` | Quick Look | `client.quick_look` |
| `cmd+f` | Find… | `client.find.open` |
| `cmd+g` | Find Next | `client.find.next` |
| `shift+cmd+g` | Find Previous | `client.find.previous` |
| `shift+cmd+=`, `cmd+=` | Increase Font Size | `client.font.increase` |
| `cmd+-` | Decrease Font Size | `client.font.decrease` |
| `cmd+[Digit0]` | Reset Font Size | `client.font.reset` |
| `cmd+/` | Toggle Sidebar | `client.sidebar.toggle` |
| `cmd+.` | Toggle Activity | `client.sidebar.activity.toggle` |
| `alt+cmd+f` | Focus Tab Filter | `client.sidebar.filter.focus` |
| `shift+cmd+s` | Toggle Toolbar Layout | `client.tab_style.toggle` |
| `alt+cmd+t` | Reveal Toolbar | `client.toolbar.reveal` |
| `alt+shift+cmd+t` | Reveal Pane Header | `client.pane_header.reveal` |

## Sessions

| Shortcut | Action | Command |
| --- | --- | --- |
| `cmd+n` | New Session | `session.new` |
| `alt+cmd+n` | New Session on Host… | `session.new.on_host` |
| `cmd+k` | Change Session… | `session.switch` |
| `shift+cmd+t` | Undo Close | `session.undo_close` |
| `cmd+r` | Refresh Sessions | `session.refresh` |

## Panes

| Shortcut | Action | Command |
| --- | --- | --- |
| `shift+cmd+left` | Split Pane Left | `pane.split.left` |
| `cmd+d`, `shift+cmd+right` | Split Pane Right | `pane.split.right` |
| `shift+cmd+up` | Split Pane Up | `pane.split.up` |
| `shift+cmd+d`, `shift+cmd+down` | Split Pane Down | `pane.split.down` |
| `cmd+enter` | Split Pane Best Fit | `pane.split.auto` |
| `alt+cmd+left` | Focus Pane Left | `pane.focus.left` |
| `alt+cmd+right` | Focus Pane Right | `pane.focus.right` |
| `alt+cmd+up` | Focus Pane Up | `pane.focus.up` |
| `alt+cmd+down` | Focus Pane Down | `pane.focus.down` |
| `cmd+]` | Focus Next Pane | `pane.focus_next` |
| `cmd+[` | Focus Previous Pane | `pane.focus_previous` |
| `alt+shift+cmd+left` | Move Pane Left | `pane.move.left` |
| `alt+shift+cmd+right` | Move Pane Right | `pane.move.right` |
| `alt+shift+cmd+up` | Move Pane Up | `pane.move.up` |
| `alt+shift+cmd+down` | Move Pane Down | `pane.move.down` |
| `alt+cmd+enter` | Float Pane | `pane.float` |
| `alt+cmd+m` | Minimize Floating Window | `pane.minimize_floating` |
| `alt+shift+cmd+enter` | Minimize All Floating Windows | `pane.minimize_all_floating` |
| `shift+cmd+enter` | Zoom Pane | `pane.zoom` |
| `cmd+w` | Close Pane | `pane.close` |
| `shift+cmd+g` | Go to Directory… | `pane.go_to_directory` |
| `cmd+p` | Go to Anything… | `pane.go_to` |
| `ctrl+cmd+i` | Insert Path… | `pane.insert_path` |
| `shift+cmd+c` | Enter Copy Mode | `pane.copy_mode.enter` |
| `esc`, `q` | Exit Copy Mode | `pane.copy_mode.exit` |
| `h`, `left`, `l`, `right`, `k`, `up`, `j`, `down`, `w`, `b`, `e`, `shift+w`, `shift+b`, `shift+e`, `0`, `home`, `shift+6`, `shift+4`, `end`, `shift+h`, `shift+m`, `shift+l`, `ctrl+u`, `ctrl+d`, `ctrl+b`, `pageup`, `ctrl+f`, `pagedown`, `ctrl+y`, `ctrl+e`, `g`, `shift+g`, `shift+[`, `shift+]`, `shift+left`, `shift+right`, `shift+up`, `shift+down`, `alt+shift+left`, `alt+shift+right`, `shift+cmd+left`, `shift+cmd+right`, `shift+home`, `shift+end`, `shift+pageup`, `shift+pagedown`, `shift+cmd+up`, `shift+cmd+down` | Move Copy Mode Cursor | `pane.copy_mode.move` |
| `v`, `shift+v`, `ctrl+v` | Select in Copy Mode | `pane.copy_mode.select` |
| `o` | Swap Copy Mode Selection Ends | `pane.copy_mode.swap_ends` |
| `y`, `enter` | Yank Copy Mode Selection | `pane.copy_mode.yank` |
| `shift+d` | Yank to End of Line in Copy Mode | `pane.copy_mode.copy_to_line_end` |
| `/`, `shift+/` | Search in Copy Mode | `pane.copy_mode.search` |
| `n`, `shift+n` | Repeat Copy Mode Search | `pane.copy_mode.search_again` |
| `f`, `shift+f`, `t`, `shift+t` | Find Character in Copy Mode | `pane.copy_mode.find` |
| `;`, `,` | Repeat Copy Mode Character Find | `pane.copy_mode.find_again` |
| `0`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9` | Type Copy Mode Count | `pane.copy_mode.count` |
| `cmd+backspace`, `cmd+left`, `cmd+right`, `alt+left`, `alt+right` | Send Key | `pane.send_key` |

-- Prompts and input parsers shared by project/directory/clone actions.

local util = require("util")
local ui = require("lib.ui")
local presets = require("lib.presets")

local M = {}

function M.validate_relative_name(raw)
  local name = util.trim(raw or "")
  if name == "" then
    return nil, "Name cannot be empty"
  end
  if name:sub(1, 1) == "/" or name:sub(1, 2) == "~/" or name == "~" then
    return nil, "Use a relative name under the selected root: " .. name
  end
  name = name:gsub("/+$", "")
  if name == "" then
    return nil, "Name cannot be empty"
  end
  for part in name:gmatch("[^/]+") do
    if part == "." or part == ".." then
      return nil, "Name cannot contain '.' or '..' segments"
    end
  end
  return name
end

function M.pick_root(ctx, home, requested_root)
  if requested_root ~= nil and util.trim(requested_root) ~= "" then
    return util.normalize_path(requested_root, home)
  end

  local items = {}
  local seen = {}
  local function add_root(path, title, detail)
    local norm = util.normalize_path(path, home)
    if norm == "" or seen[norm] then
      return
    end
    seen[norm] = true
    items[#items + 1] = {
      id = norm,
      title = title,
      subtitle = util.display_path(norm, home),
      icon = "folder",
      detail = detail,
    }
  end

  for _, entry in ipairs(presets.roots) do
    add_root(entry.path, entry.label, entry.detail)
  end

  local cwd = ctx and util.active_block_cwd(ctx, home) or nil
  if cwd ~= nil and cwd ~= home then
    add_root(cwd, util.label_for_path(cwd, home), "current")
  end

  local answer = ui.pick({
    title = "Choose parent directory",
    placeholder = "Filter roots, or type a custom path",
    confirm = "Select",
    allow_other = true,
    items = items,
  }, "root picker")
  if answer == nil then
    return nil
  end
  local norm = util.normalize_path(ui.value(answer), home)
  if norm == "" then
    return nil
  end
  return norm
end

function M.prompt_name(title, placeholder, requested_name)
  local raw = requested_name
  if raw == nil or util.trim(raw) == "" then
    raw = ui.input({
      title = title,
      placeholder = placeholder,
      confirm = "Create",
    }, "name prompt")
    if raw == nil then
      return nil
    end
  end
  local valid, err = M.validate_relative_name(raw)
  if valid == nil then
    error(err, 0)
  end
  return valid
end

function M.list_crucible_templates(home)
  local template_dir = home .. "/personal/projects/crucible/templates"
  local available = home ~= "" and util.list_dir_set(template_dir, home) or {}

  local ordered = {}
  local seen = {}
  local function add(name)
    if not seen[name] then
      seen[name] = true
      ordered[#ordered + 1] = name
    end
  end

  if next(available) == nil then
    for _, name in ipairs(presets.crucible_templates) do
      add(name)
    end
    return ordered
  end

  for _, name in ipairs(presets.crucible_templates) do
    if available[name] then
      add(name)
    end
  end
  local extras = {}
  for name in pairs(available) do
    if not seen[name] then
      extras[#extras + 1] = name
    end
  end
  table.sort(extras)
  for _, name in ipairs(extras) do
    add(name)
  end
  return ordered
end

function M.pick_crucible_template(home, requested)
  if requested ~= nil and util.trim(requested) ~= "" then
    return util.trim(requested)
  end

  local items = {}
  for _, name in ipairs(M.list_crucible_templates(home)) do
    items[#items + 1] = {
      id = name,
      title = name,
      icon = "code",
    }
  end

  local answer = ui.pick({
    title = "Crucible template",
    placeholder = "Filter templates, or type a template name",
    confirm = "Use template",
    allow_other = true,
    items = items,
  }, "template picker")
  if answer == nil then
    return nil
  end
  local name = util.trim(ui.value(answer))
  if name == "" then
    return nil
  end
  return name
end

function M.parse_clone_spec(raw, override_name)
  local text = util.trim(raw or "")
  if text == "" then
    return nil, "Repository URL or owner/repo is required"
  end

  local parts = {}
  for token in text:gmatch("%S+") do
    parts[#parts + 1] = token
  end
  local spec = parts[1]
  local custom_name = override_name
  if (custom_name == nil or util.trim(custom_name) == "") and #parts >= 2 then
    custom_name = parts[2]
  end

  local is_gh_shorthand = spec:match("^[%w%._%-]+/[%w%._%-]+$") ~= nil
  local derived = spec:gsub("/+$", ""):gsub("%.git$", "")
  derived = derived:match("([^/:]+)$") or ""

  local folder = (custom_name ~= nil and util.trim(custom_name) ~= "") and custom_name or derived
  local valid_folder, folder_err = M.validate_relative_name(folder)
  if valid_folder == nil then
    return nil, folder_err
  end

  return {
    kind = is_gh_shorthand and "gh" or "git",
    spec = spec,
    name = valid_folder,
  }
end

function M.pick_scaffold_cmd(project_name, requested)
  if requested ~= nil and util.trim(requested) ~= "" then
    return util.trim(requested)
  end

  local leaf = project_name:match("([^/]+)$") or project_name
  local items = {}
  for _, preset in ipairs(presets.scaffold_commands) do
    local cmd = preset.id == "go mod init" and ("go mod init " .. leaf) or preset.id
    items[#items + 1] = {
      id = cmd,
      title = preset.title,
      subtitle = cmd,
      detail = preset.detail,
      icon = preset.icon,
    }
  end

  local answer = ui.pick({
    title = "Scaffold command",
    placeholder = "Pick a preset, or type any command (runs inside new dir)",
    confirm = "Create & Run",
    allow_other = true,
    items = items,
  }, "scaffold command picker")
  if answer == nil then
    return nil
  end
  local cmd = util.trim(ui.value(answer))
  if cmd == "" then
    return nil
  end
  return cmd
end

return M

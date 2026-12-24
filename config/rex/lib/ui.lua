-- Shared wrappers around rex.ui.pick and rex.ui.input.
--
-- Treats cancelled/timeout as a silent nil return and raises a clear error
-- for no_client, unsupported, busy, or failed. Direct calls preserve Rex's
-- ability to yield inside rex.action run functions.

local M = {}

function M.unwrap(value, why, detail, context)
  if value ~= nil then
    return value
  end
  if why == "cancelled" or why == "timeout" then
    return nil
  end
  error(context .. ": " .. tostring(why) .. (detail and (": " .. detail) or ""), 0)
end

function M.pick(opts, context)
  local value, why, detail = rex.ui.pick(opts)
  return M.unwrap(value, why, detail, context or opts.title or "picker")
end

function M.input(opts, context)
  local value, why, detail = rex.ui.input(opts)
  return M.unwrap(value, why, detail, context or opts.title or "input")
end

function M.value(answer)
  return type(answer) == "table" and answer.text or answer
end

return M

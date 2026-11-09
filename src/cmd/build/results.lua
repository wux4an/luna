-- The files a build script's run leaves in luna's cache (request.lua for the
-- child, results.lua for the driver): plain Lua tables written as text and
-- read back with no environment, so a damaged file cannot run anything.
local fs = require("@std.fs")
local internal = require("luna.internal")

local results = {}

local function write(value, out, depth)
  local kind = type(value)
  if kind == "string" then
    out[#out + 1] = ("%q"):format(value):gsub("\\\n", "\\n")
  elseif kind == "number" or kind == "boolean" then
    out[#out + 1] = tostring(value)
  elseif kind == "table" then
    out[#out + 1] = "{"
    local keys = {}
    for key in pairs(value) do
      if not (type(key) == "number" and key >= 1 and key <= #value and key == math.floor(key)) then
        keys[#keys + 1] = key
      end
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, item in ipairs(value) do
      write(item, out, depth + 1)
      out[#out + 1] = ","
    end
    for _, key in ipairs(keys) do
      out[#out + 1] = "["
      write(key, out, depth + 1)
      out[#out + 1] = "]="
      write(value[key], out, depth + 1)
      out[#out + 1] = ","
    end
    out[#out + 1] = "}"
  else
    error("results: cannot write a " .. kind, 0)
  end
end

---A value (tables of strings, numbers and booleans) as Lua text.
---@param value table
---@return string
function results.encode(value)
  local out = { "return " }
  write(value, out, 0)
  return table.concat(out)
end

---The value of Lua text made by `encode`, or nil and why.
---@param text string
---@return table?
---@return string? err
function results.decode(text)
  if text:byte(1) == 27 then return nil, "bytecode" end
  local chunk, err = loadstring(text, "=results")
  if not chunk then return nil, err end
  setfenv(chunk, {})
  local ok, value = pcall(chunk)
  if not ok or type(value) ~= "table" then return nil, "not a table" end
  return value
end

---Writes `value` to `path` through a temporary file next to it, so a
---reader never sees half of it.
---@param path string
---@param value table
---@param mode? string the file's permissions, as `"600"`
---@return boolean? ok
---@return string? err
function results.save(path, value, mode)
  local temporary = ("%s.%d.tmp"):format(path, internal.pid())
  local ok, err = fs.write(temporary, results.encode(value), { mode = mode })
  if not ok then return nil, err end
  ok, err = fs.rename(temporary, path)
  if not ok then
    fs.remove(temporary)
    return nil, err
  end
  return true
end

---Reads what `save` wrote: nil when the file is missing or damaged.
---@param path string
---@return table?
function results.load(path)
  local text = fs.read(path)
  if not text then return nil end
  return (results.decode(text))
end

return results

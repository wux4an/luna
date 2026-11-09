-- What a script hands to @std.build is read once (internals/specs/build-script.md,
-- decision 36): a table with a metatable can answer differently every time
-- it is read (a name that is safe when it is checked and `../../x` when it is
-- used), so the calls take a plain copy of each spec and list at their
-- entrance and use only the copy. A table with a metatable is refused,
-- whatever the metatable holds.
local spec = {}

---What a field holds when it is a table that cannot be copied.
spec.INVALID = setmetatable({}, { __tostring = function() return "invalid" end })

local getmetatable_of = debug.getmetatable

---Whether a value is a table with no metatable at all (`debug.getmetatable`
---also sees one that hides itself with `__metatable`).
---@param value any
---@return boolean
function spec.plain(value)
  return type(value) == "table" and getmetatable_of(value) == nil
end

---A copy of a list of strings, or nil when it is not one: a table with a
---metatable, or an item that is not a string.
---@param value any
---@return string[]?
function spec.list(value)
  if not spec.plain(value) then return nil end
  local copy = {}
  for index, item in ipairs(value) do
    if type(item) ~= "string" then return nil end
    copy[index] = item
  end
  return copy
end

---A plain copy of a table of options, each field read once. `fields` says
---how: `list` (a list of strings, a copy), `scalar` (a string, number or
---boolean as it is; a table is `spec.INVALID`) or `keep` (as `scalar`, and a
---plain table of scalars is copied one level). An absent field is nil.
---@param value any
---@param fields table<string, "list"|"scalar"|"keep">
---@return table? copy nil when `value` is not a plain table
function spec.take(value, fields)
  if not spec.plain(value) then return nil end
  local copy = {}
  for name, kind in pairs(fields) do
    local item = value[name]
    if kind == "list" then
      if item ~= nil then copy[name] = spec.list(item) or spec.INVALID end
    elseif type(item) == "table" then
      local flat = kind == "keep" and spec.plain(item) and {}
      if flat then
        for key, inner in pairs(item) do
          if type(key) ~= "string" or type(inner) == "table" or type(inner) == "function" then
            flat = nil
            break
          end
          flat[key] = inner
        end
      end
      copy[name] = flat or spec.INVALID
    elseif type(item) == "function" or type(item) == "userdata" or type(item) == "thread" then
      copy[name] = spec.INVALID
    else
      copy[name] = item
    end
  end
  return copy
end

return spec

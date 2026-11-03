-- Reads and writes YAML: the configuration files and manifests that people
-- write by hand.
--
-- [`decode`] reads a document, and [`encode`] writes one back in block style.
-- Types follow YAML 1.2's Core Schema, so `yes`, `no`, `on` and `off` are
-- strings. An anchor is the same table wherever it is used, and `<<` merge
-- keys are applied. A `null` keeps its place as [`null`].
--
-- # Examples
--
-- ```lua
-- local config = assert(yaml.decode("name: luna\nports: [80, 443]\n"))
-- config.ports[2] --> 443
-- yaml.encode({ tags = { "lua", "c" } }) --> "tags:\n- lua\n- c\n"
-- ```

-- (Developer notes: the native core is src/std/yaml/native.c (@std.yaml.native):
-- libyaml's event parser and the writer. internals/specs/std-yaml.md.)

local encoding = require("@std.encoding")
local core = require("@std.yaml.native")
require("@std.int64") -- integers beyond 2^53 are int64 values

---@class std.yaml
local yaml = {}

--- The type of [`null`]: a sentinel userdata, compared with `==`.
---
--- # Examples
---
--- ```lua
--- type(yaml.null) --> "userdata"
--- ```
---@class std.yaml.null

--- The sentinel for YAML's `null` (`null`, `~` or an empty value). [`decode`]
--- returns it, so a `null` keeps its key or its place in a list. A `nil` would
--- erase them.
---
--- # Examples
---
--- ```lua
--- yaml.decode("a: ~").a == yaml.null --> true
--- ```
---@type std.yaml.null
yaml.null = newproxy(true) --[[@as std.yaml.null]]
getmetatable(yaml.null).__tostring = function() return "yaml.null" end

-- The metatable of sequences: decoded lists carry it, and `yaml.array`
-- marks tables with it, so an empty list stays a list.
local ARRAY = {}

--- Marks a table as a YAML sequence, so an empty one is written `[]`. Without an
--- argument, makes an empty sequence. Decoded sequences are marked already.
---
--- # Examples
---
--- ```lua
--- yaml.encode(yaml.array()) --> "[]\n"
--- ```
---
--- # Raises
---
--- Raises if `t` already has a metatable.
---
--- ```lua should-raise
--- yaml.array(setmetatable({}, {}))
--- ```
---@param t? table the table to mark; an empty table when omitted
---@return table sequence the marked table
function yaml.array(t)
  if t == nil then t = {} end
  if type(t) ~= "table" then
    error(("bad argument #1 to 'array' (table expected, got %s)"):format(type(t)), 2)
  end
  local mt = getmetatable(t)
  if mt ~= nil and mt ~= ARRAY then error("yaml.array: the table already has a metatable", 2) end
  return setmetatable(t, ARRAY)
end

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function check_opts(opts, func)
  if opts == nil then return {} end
  if type(opts) ~= "table" then
    error(("bad argument #2 to '%s' (table expected, got %s)"):format(func, type(opts)), 3)
  end
  if opts.tags ~= nil and type(opts.tags) ~= "table" then error(func .. ": opts.tags must be a table", 3) end
  return opts
end

-- The handler of tags the core does not know: `!!binary`, then
-- `opts.tags`. Returns true, value or false, message.
local function tag_handler(opts)
  local tags = opts.tags or {}
  return function(tag, value)
    local convert = tags[tag]
    if convert then return true, convert(value) end
    if tag == "!!binary" then
      if type(value) ~= "string" then return false, "!!binary on a collection" end
      local bytes = encoding.base64.decode((value:gsub("%s", "")))
      if not bytes then return false, "invalid !!binary value" end
      return true, bytes
    end
    return false, "unknown tag " .. tag
  end
end

--- Decodes the first document of a YAML text.
---
--- Sequences come back marked with [`array`]. An alias is the same table as its
--- anchor, and `<<` merges are applied. `opts.tags` converts the other tags.
---
--- # Examples
---
--- ```lua
--- local config = assert(yaml.decode("name: luna\nports: [80, 443]\n"))
--- config.name --> "luna"
--- config.ports[2] --> 443
--- yaml.decode("on") --> "on"
--- ```
---
--- With a converter for a tag:
---
--- ```lua
--- local point = yaml.decode("p: !point 1,2", { tags = { ["!point"] = function(text)
---  return { x = tonumber(text:match("^(%d+)")) }
--- end } })
--- point.p.x --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: the text is not valid YAML, or it has a tag that no converter
---  knows. The message names the line and the column.
---
--- ```lua
--- local value, message, code = yaml.decode("a: [")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string, or `opts` is not a table.
---
--- ```lua should-raise
--- yaml.decode(nil)
--- ```
---@param text string the YAML text
---@param opts? std.yaml.decode_options how to decode
---@return any value the decoded value; `yaml.null` for an empty or null document
---@return string? err why the text is not valid YAML, with its line and column
---@return string? code a stable code (see Errors)
function yaml.decode(text, opts)
  check_string(text, 1, "decode")
  opts = check_opts(opts, "decode")
  return core.decode(text, false, yaml.null, ARRAY, tag_handler(opts))
end

--- Decodes every document of a YAML stream, separated by `---`, as a list.
---
--- # Examples
---
--- ```lua
--- local manifests = assert(yaml.decode_all("kind: A\n---\nkind: B\n"))
--- #manifests --> 2
--- manifests[2].kind --> "B"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: a document is not valid YAML. The message names the line and the
---  column.
---
--- ```lua
--- local documents, message, code = yaml.decode_all("a: [")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string, or `opts` is not a table.
---
--- ```lua should-raise
--- yaml.decode_all(nil)
--- ```
---@param text string the YAML stream
---@param opts? std.yaml.decode_options how to decode
---@return any[]? documents the documents, in order
---@return string? err why a document is not valid YAML
---@return string? code a stable code (see Errors)
function yaml.decode_all(text, opts)
  check_string(text, 1, "decode_all")
  opts = check_opts(opts, "decode_all")
  return core.decode(text, true, yaml.null, ARRAY, tag_handler(opts))
end

local function indent_of(opts, func)
  if opts == nil then return 2 end
  if type(opts) ~= "table" then
    error(("bad argument #2 to '%s' (table expected, got %s)"):format(func, type(opts)), 3)
  end
  local indent = opts.indent
  if indent == nil then return 2 end
  if type(indent) ~= "number" or indent ~= math.floor(indent) or indent < 2 or indent > 9 then
    error(func .. ": opts.indent must be an integer from 2 to 9", 3)
  end
  return indent
end

--- Writes a value as block-style YAML.
---
--- Keys are sorted: null, then numbers, strings and booleans. A string is quoted
--- only when it would read back as another type. Text with line breaks is
--- written as `|` blocks, and bytes that are not UTF-8 as `!!binary`. A table is a
--- sequence if it is marked with [`array`] or its keys are 1 to n; an empty
--- table that is not marked is `{}`.
---
--- # Examples
---
--- ```lua
--- yaml.encode({ name = "luna", tags = { "lua", "c" } }) --> "name: luna\ntags:\n- lua\n- c\n"
--- ```
---
--- With `indent`, nested mappings are indented by that many spaces:
---
--- ```lua
--- yaml.encode({ a = { b = { 1 } } }, { indent = 4 }) --> "a:\n    b:\n    - 1\n"
--- ```
---
--- # Raises
---
--- Raises for a cycle, a function, a thread or another userdata, and for an
--- `indent` that is not an integer from 2 to 9.
---
--- ```lua should-raise
--- yaml.encode({ f = print })
--- ```
---@param value any the value to write
---@param opts? std.yaml.encode_options how to write
---@return string text the YAML text
function yaml.encode(value, opts)
  return core.encode(value, false, indent_of(opts, "encode"), yaml.null, ARRAY)
end

--- Writes several documents, each after a `---` line.
---
--- # Examples
---
--- ```lua
--- local text = yaml.encode_all({ { kind = "Service" }, { kind = "Deployment" } })
--- text --> "---\nkind: Service\n---\nkind: Deployment\n"
--- ```
---
--- # Raises
---
--- Raises if `documents` is not a table.
---
--- ```lua should-raise
--- yaml.encode_all("x")
--- ```
---@param documents any[] the documents, in order
---@param opts? std.yaml.encode_options how to write
---@return string text the YAML text
function yaml.encode_all(documents, opts)
  if type(documents) ~= "table" then
    error(("bad argument #1 to 'encode_all' (table expected, got %s)"):format(type(documents)), 2)
  end
  return core.encode(documents, true, indent_of(opts, "encode_all"), yaml.null, ARRAY)
end

--- The options of [`encode`] and [`encode_all`].
---
--- # Examples
---
--- ```lua
--- yaml.encode({ a = 1 }, { indent = 4 }) --> "a: 1\n"
--- ```
---@class std.yaml.encode_options
---@field indent? integer spaces per level, from 2 to 9; 2 by default

--- The options of [`decode`] and [`decode_all`].
---
--- # Examples
---
--- ```lua
--- local point = yaml.decode("p: !point 1,2", { tags = { ["!point"] = function(text) return text end } })
--- point.p --> "1,2"
--- ```
---@class std.yaml.decode_options
---@field tags? table<string, fun(value: any): any> converters for other tags, by tag (`"!point"`, `"!!set"`); a tag without one is an error

return yaml

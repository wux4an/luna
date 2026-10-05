-- @std.yaml: YAML for the files people write by hand
-- (docs/specs/std-yaml.md). libyaml's event parser (the native core
-- src/std/yaml/native.c, @std.yaml.native) with YAML 1.2's Core Schema,
-- anchors that share tables, merge keys and several documents.
local core = require("@std.yaml.native")
local encoding = require("@std.encoding")
require("@std.int64") -- integers beyond 2^53 are int64 values

---@class std.yaml
local yaml = {}

--- Sentinel for YAML's `null` (`null`, `~` or an empty value): decoding
--- returns it, so a `null` keeps its key or its place in a list (a `nil`
--- would erase it).
---
--- ```lua
--- local v = yaml.decode("a: ~")
--- assert(v.a == yaml.null)
--- ```
---@class std.yaml.null
yaml.null = newproxy(true) --[[@as std.yaml.null]]
getmetatable(yaml.null).__tostring = function() return "yaml.null" end

-- The metatable of sequences: decoded lists carry it, and `yaml.array`
-- marks tables with it, so an empty list stays a list.
local ARRAY = {}

--- Marks a table (or a new one, without an argument) as a YAML sequence,
--- so an empty one is written `[]`. Decoded sequences are marked already.
---
--- ```lua
--- yaml.array()   -- an empty list
--- ```
---@param t? table
---@return table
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

--- Decodes the first document of a YAML text. Types follow YAML 1.2's
--- Core Schema (`yes`, `no`, `on` and `off` are strings); sequences come
--- back marked with `yaml.array`; an alias is the same table as its
--- anchor; `<<` merges are applied. On invalid text it returns `nil`, a
--- message with line and column, and `"invalid"`.
---
--- ```lua
--- local config = assert(yaml.decode("name: luna\nports: [80, 443]\n"))
--- print(config.name, config.ports[2])   --> luna 443
--- ```
---@param text string
---@param opts? std.yaml.decode_options
---@return any value `yaml.null` for an empty or null document
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function yaml.decode(text, opts)
    check_string(text, 1, "decode")
    opts = check_opts(opts, "decode")
    return core.decode(text, false, yaml.null, ARRAY, tag_handler(opts))
end

--- Decodes every document of a YAML stream (separated by `---`), as a
--- list.
---
--- ```lua
--- for _, manifest in ipairs(assert(yaml.decode_all(text))) do print(manifest.kind) end
--- ```
---@param text string
---@param opts? std.yaml.decode_options
---@return any[]? documents
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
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

--- Writes a value as block-style YAML: keys sorted (null, numbers,
--- strings, booleans), strings quoted only when they would read back as
--- something else, text with line breaks as `|` blocks, bytes that are
--- not UTF-8 as `!!binary`. Sequences are tables marked with
--- `yaml.array` or with keys 1..n; an empty unmarked table is `{}`.
--- Cycles, functions, threads and other userdata raise.
---
--- ```lua
--- print(yaml.encode({name = "luna", tags = {"lua", "c"}}))
--- --> name: luna
--- --> tags:
--- --> - lua
--- --> - c
--- ```
---@param value any
---@param opts? std.yaml.encode_options
---@return string
function yaml.encode(value, opts)
    return core.encode(value, false, indent_of(opts, "encode"), yaml.null, ARRAY)
end

--- Writes several documents, each after `---`.
---
--- ```lua
--- io.write(yaml.encode_all({{kind = "Service"}, {kind = "Deployment"}}))
--- ```
---@param documents any[]
---@param opts? std.yaml.encode_options
---@return string
function yaml.encode_all(documents, opts)
    if type(documents) ~= "table" then
        error(("bad argument #1 to 'encode_all' (table expected, got %s)"):format(type(documents)), 2)
    end
    return core.encode(documents, true, indent_of(opts, "encode_all"), yaml.null, ARRAY)
end

---@class std.yaml.encode_options
---@field indent? integer spaces per level, 2 to 9 (default 2)

---@class std.yaml.decode_options
---@field tags? table<string, fun(value: any): any> converters for other tags, by tag (`"!point"`, `"!!set"`)

return yaml

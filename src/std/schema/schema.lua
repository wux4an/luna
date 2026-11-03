-- Validates data against a declared shape: configuration files, JSON bodies
-- and command-line flags.
--
-- Build a schema with the constructors of this module, such as [`table`],
-- [`string`] and [`integer`], then check a value with [`Schema:validate`].
-- Validation never changes its input: the copy it returns has the defaults
-- filled in. Every problem is reported at once, in a fixed order, and each one
-- names its path, such as `server.port` or `tags[2]`.
--
-- # Examples
--
-- ```lua
-- local Config = schema.table({
--   name = schema.string({ min = 1 }),
--   port = schema.integer({ min = 1, max = 65535, default = 8080 }),
-- }, { strict = true })
-- local config = assert(Config:validate({ name = "app" }))
-- config.port --> 8080
-- local _, err = Config:validate({ name = "", port = 0 })
-- err --> "name: must be at least 1 characters"
-- ```
--
-- # Topics
--
-- ## Scalars
-- - [`string`]
-- - [`number`]
-- - [`integer`]
-- - [`boolean`]
-- - [`literal`]
-- - [`one_of`]
-- - [`any`]
--
-- ## Collections
-- - [`table`]
-- - [`list`]
-- - [`map`]
--
-- ## Combinators
-- - [`optional`]
-- - [`nullable`]
-- - [`union`]
-- - [`custom`]

-- (Developer notes: a Lua module with no native core. Schemas are plain tables
-- with a metatable; internals/specs/std-schema.md.)

---@class std.schema
local schema = {}

--- A schema: what the constructors of this module return. It checks values with
--- [`Schema:validate`] and [`Schema:check`].
---
--- # Examples
---
--- ```lua
--- local port = schema.integer({ min = 1, max = 65535 })
--- port:validate(8080) --> 8080
--- port.kind --> "integer"
--- ```
---@class std.schema.Schema
---@field kind string the constructor's name, such as `"integer"`
---@field opts table the options the schema was made with
--- The check of one value at `path`: it adds each problem to `errors` and returns
--- the value to keep. [`Schema:validate`] calls it.
---
--- # Examples
---
--- ```lua
--- local s = schema.string({ min = 2 })
--- local errors = {}
--- s.run(s, "a", "name", errors)
--- errors[1].message --> "must be at least 2 characters"
--- ```
---@field run fun(s: std.schema.Schema, value: any, path: string, errors: table): any the check of one value
local Schema = {}
Schema.__index = Schema

local function new(kind, opts, run)
  return setmetatable({ kind = kind, opts = opts or {}, run = run }, Schema)
end

local function is_schema(x) return getmetatable(x) == Schema end

local function check_opts(opts, func)
  if opts ~= nil and type(opts) ~= "table" then
    error(("bad argument to 'schema.%s' (options table expected, got %s)"):format(func, type(opts)), 3)
  end
  return opts or {}
end

-- --- paths and errors --------------------------------------------------------

local function key_path(path, key)
  if type(key) == "number" then return ("%s[%d]"):format(path, key) end
  if type(key) == "string" and key:match("^[%a_][%w_]*$") then
    return path == "" and key or path .. "." .. key
  end
  return ("%s[%s]"):format(path, type(key) == "string" and ("%q"):format(key) or tostring(key))
end

-- A context: the errors so far.
local function fail(errors, path, message)
  errors[#errors + 1] = { path = path, message = message }
  return nil
end

-- The message of a rule: the schema's override, or the default.
local function message(s, rule, default)
  local messages = s.opts.messages
  if messages and messages[rule] then return messages[rule] end
  if rule == "type" and s.opts.message then return s.opts.message end
  return default
end

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return setmetatable(out, getmetatable(v))
end

-- Validates `value` (present or not) at `path`. Returns the value to keep
-- (nil for absent optional values) and whether it was valid. A default is
-- validated too, so a default table gets its own fields' defaults.
local function validate(s, value, path, errors)
  if value == nil and s.opts.default ~= nil then value = copy(s.opts.default) end
  if value == nil then
    if s.kind == "optional" then return nil, true end
    fail(errors, path, message(s, "required", "required"))
    return nil, false
  end
  local count = #errors
  local result = s.run(s, value, path, errors)
  return result, #errors == count
end

-- --- scalars ------------------------------------------------------------------

local function length(str)
  local _, n = str:gsub("[^\128-\191]", "")
  return n
end

--- Returns a schema for a string, with optional limits on its length and its
--- content.
---
--- The length counts characters, so `"ñ"` has length 1.
---
--- # Examples
---
--- ```lua
--- schema.string({ min = 2, max = 4 }):validate("abc") --> "abc"
--- ```
---
--- With a pattern:
---
--- ```lua
--- local _, err = schema.string({ pattern = "^%l+$" }):validate("ABC")
--- err --> "must match ^%l+$"
--- ```
---
--- # Raises
---
--- Raises if `opts` is not a table.
---
--- ```lua should-raise
--- schema.string(1)
--- ```
---@param opts? table `min` and `max`: the limits on length, in characters; `pattern`: a Lua pattern the string matches; `match`: a function that returns `true`, or `false` and a message; `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of a string
function schema.string(opts)
  return new("string", check_opts(opts, "string"), function(s, v, path, errors)
    local o = s.opts
    if type(v) ~= "string" then return fail(errors, path, message(s, "type", "must be a string")) end
    local n = (o.min or o.max) and length(v)
    if o.min and n < o.min then
      return fail(errors, path, message(s, "min", ("must be at least %d characters"):format(o.min)))
    end
    if o.max and n > o.max then
      return fail(errors, path, message(s, "max", ("must be at most %d characters"):format(o.max)))
    end
    if o.pattern and not v:find(o.pattern) then
      return fail(errors, path, message(s, "pattern", ("must match %s"):format(o.pattern)))
    end
    if o.match then
      local ok, err = o.match(v)
      if not ok then return fail(errors, path, message(s, "match", err or "is not valid")) end
    end
    return v
  end)
end

local function numeric(kind, opts)
  return new(kind, check_opts(opts, kind), function(s, v, path, errors)
    local o = s.opts
    local integer = kind == "integer"
    local ok = type(v) == "number" and v == v
    if ok and integer then ok = v == math.floor(v) and v ~= math.huge and v ~= -math.huge end
    if not ok and integer and type(v) == "userdata" then
      local int64 = package.loaded["@std.int64"]
      ok = int64 ~= nil and int64.is(v)
      if ok then
        if (o.min and v:lt(o.min)) or (o.max and not v:le(o.max)) then ok = false end
        if ok then return v end
      end
    end
    if ok and ((o.min and v < o.min) or (o.max and v > o.max)) then ok = false end
    if ok then return v end
    local what = integer and "an integer" or "a number"
    local range = ""
    if o.min and o.max then
      range = (" from %s to %s"):format(o.min, o.max)
    elseif o.min then
      range = (" of at least %s"):format(o.min)
    elseif o.max then
      range = (" of at most %s"):format(o.max)
    end
    return fail(errors, path, message(s, "type", ("must be %s%s"):format(what, range)))
  end)
end

--- Returns a schema for a number other than NaN.
---
--- # Examples
---
--- ```lua
--- schema.number({ max = 1 }):validate(0.5) --> 0.5
--- local _, err = schema.number():validate(0 / 0)
--- err --> "must be a number"
--- ```
---@param opts? table `min` and `max`: the inclusive limits; `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of a number
function schema.number(opts) return numeric("number", opts) end

--- Returns a schema for a whole number, or for an `@std.int64` value.
---
--- # Examples
---
--- ```lua
--- schema.integer({ min = 1, max = 65535 }):validate(8080) --> 8080
--- local _, err = schema.integer({ min = 1, max = 65535 }):validate(0)
--- err --> "must be an integer from 1 to 65535"
--- ```
---@param opts? table `min` and `max`: the inclusive limits; `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of an integer
function schema.integer(opts) return numeric("integer", opts) end

--- Returns a schema for `true` or `false`.
---
--- # Examples
---
--- ```lua
--- schema.boolean():validate(false) --> false
--- local _, err = schema.boolean():validate("yes")
--- err --> "must be true or false"
--- ```
---@param opts? table `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of a boolean
function schema.boolean(opts)
  return new("boolean", check_opts(opts, "boolean"), function(s, v, path, errors)
    if type(v) ~= "boolean" then return fail(errors, path, message(s, "type", "must be true or false")) end
    return v
  end)
end

local function show(v)
  return type(v) == "string" and ("%q"):format(v) or tostring(v)
end

--- Returns a schema that accepts exactly `value`.
---
--- # Examples
---
--- ```lua
--- schema.literal("v1"):validate("v1") --> "v1"
--- local _, err = schema.literal("v1"):validate("v2")
--- err --> 'must be "v1"'
--- ```
---@param value any the only value the schema accepts
---@param opts? table `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of that value
function schema.literal(value, opts)
  return new("literal", check_opts(opts, "literal"), function(s, v, path, errors)
    if v ~= value then return fail(errors, path, message(s, "type", "must be " .. show(value))) end
    return v
  end)
end

--- Returns a schema that accepts one of the values of a list.
---
--- # Examples
---
--- ```lua
--- schema.one_of({ "dev", "prod" }):validate("prod") --> "prod"
--- local _, err = schema.one_of({ "dev", "prod" }):validate("test")
--- err --> 'must be one of "dev", "prod"'
--- ```
---
--- # Raises
---
--- Raises if `values` is not a list, or is empty.
---
--- ```lua should-raise
--- schema.one_of({})
--- ```
---@param values any[] the accepted values, in the order the message lists them
---@param opts? table `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of those values
function schema.one_of(values, opts)
  if type(values) ~= "table" or #values == 0 then error("bad argument #1 to 'schema.one_of' (a list expected)", 2) end
  local allowed, shown = {}, {}
  for i, v in ipairs(values) do
    allowed[v] = true
    shown[i] = show(v)
  end
  return new("one_of", check_opts(opts, "one_of"), function(s, v, path, errors)
    if not allowed[v] then
      return fail(errors, path, message(s, "type", "must be one of " .. table.concat(shown, ", ")))
    end
    return v
  end)
end

--- Returns a schema that accepts any value other than `nil`.
---
--- # Examples
---
--- ```lua
--- schema.any():validate({ 1 }) --> {1}
--- local _, err = schema.any():validate(nil)
--- err --> "required"
--- ```
---@param opts? table `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of any value
function schema.any(opts)
  return new("any", check_opts(opts, "any"), function(_, v) return v end)
end

-- --- collections --------------------------------------------------------------

local function is_list(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then return false end
    n = n + 1
  end
  return n == #t
end

local function key_less(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then return ta < tb end
  if ta == "number" or ta == "string" then return a < b end
  return tostring(a) < tostring(b)
end

--- Returns a schema for a table with known fields, given as `{name = schema}`.
---
--- Unknown keys are kept, unless `strict` makes them errors. The fields are
--- checked in `order`, sorted by name by default, and the errors come in that
--- order too.
---
--- # Examples
---
--- ```lua
--- local point = schema.table({ x = schema.number(), y = schema.number() }, { strict = true })
--- point:validate({ x = 1, y = 2 }) --> {x = 1, y = 2}
--- local _, err = point:validate({ x = 1, z = 3 })
--- err --> "z: unknown key"
--- ```
---
--- With `rest`, every other key must match one schema:
---
--- ```lua
--- local counts = schema.table({}, { rest = schema.integer() })
--- local _, err = counts:validate({ a = 1, b = "two" })
--- err --> "b: must be an integer"
--- ```
---
--- # Raises
---
--- Raises if `fields` is not a table, a field is not a schema, or `order` does
--- not list every field.
---
--- ```lua should-raise
--- schema.table({ a = 1 })
--- ```
---@param fields table<string, std.schema.Schema> the schema of each field
---@param opts? table `strict`: other keys are errors; `rest`: the schema of other keys; `order`: the order the fields are checked in; `plain`: the table must have no metatable; `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of the table
function schema.table(fields, opts)
  if type(fields) ~= "table" then error("bad argument #1 to 'schema.table' (table expected)", 2) end
  for k, f in pairs(fields) do
    if not is_schema(f) then error(("schema.table: field %s is not a schema"):format(tostring(k)), 2) end
  end
  opts = check_opts(opts, "table")
  local order = opts.order
  if not order then
    order = {}
    for k in pairs(fields) do order[#order + 1] = k end
    table.sort(order, key_less)
  else
    local listed = {}
    for _, k in ipairs(order) do listed[k] = true end
    for k in pairs(fields) do
      if not listed[k] then error(("schema.table: field %s is not in order"):format(tostring(k)), 2) end
    end
  end
  local t = new("table", opts, function(s, v, path, errors)
    local o = s.opts
    if type(v) ~= "table" or (o.plain and getmetatable(v) ~= nil) or (next(v) ~= nil and is_list(v)) then
      return fail(errors, path, message(s, "type", "must be a table"))
    end
    local out = {}
    local others = {}
    for k in pairs(v) do
      if fields[k] == nil then others[#others + 1] = k end
    end
    table.sort(others, key_less)
    for _, k in ipairs(others) do
      if o.rest then
        local value, ok = validate(o.rest, v[k], key_path(path, k), errors)
        if ok then out[k] = value end
      elseif o.strict then
        fail(errors, key_path(path, k), message(s, "unknown", "unknown key"))
      else
        out[k] = v[k]
      end
    end
    for _, k in ipairs(order) do
      local value = validate(fields[k], v[k], key_path(path, k), errors)
      out[k] = value
    end
    return out
  end)
  -- The declared fields, for @std.http's bind (which drops what is not
  -- declared: no mass assignment).
  t.fields = fields
  return t
end

--- Returns a schema for a list whose items match `item`.
---
--- A list has the keys 1 to n. The errors of an item carry its index, such as
--- `tags[2]`.
---
--- # Examples
---
--- ```lua
--- schema.list(schema.string(), { max = 2 }):validate({ "a" }) --> {"a"}
--- local _, err = schema.list(schema.string(), { max = 2 }):validate({ "a", "b", "c" })
--- err --> "must have at most 2 items"
--- ```
---
--- # Raises
---
--- Raises if `item` is not a schema.
---
--- ```lua should-raise
--- schema.list("string")
--- ```
---@param item std.schema.Schema the schema of each item
---@param opts? table `min` and `max`: the number of items; `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of the list
function schema.list(item, opts)
  if not is_schema(item) then error("bad argument #1 to 'schema.list' (a schema expected)", 2) end
  local list
  list = new("list", check_opts(opts, "list"), function(s, v, path, errors)
    local o = s.opts
    if type(v) ~= "table" or not is_list(v) then
      return fail(errors, path, message(s, "type", "must be a list"))
    end
    if o.min and #v < o.min then
      return fail(errors, path, message(s, "min", ("must have at least %d items"):format(o.min)))
    end
    if o.max and #v > o.max then
      return fail(errors, path, message(s, "max", ("must have at most %d items"):format(o.max)))
    end
    local out = setmetatable({}, getmetatable(v))
    for i = 1, #v do out[i] = validate(item, v[i], key_path(path, i), errors) end
    return out
  end)
  list.item = item -- (for @std.http's bind)
  return list
end

--- Returns a schema for a table whose keys match `key` and whose values match
--- `value`.
---
--- # Examples
---
--- ```lua
--- local ages = schema.map(schema.string({ pattern = "^%l+$" }), schema.integer())
--- ages:validate({ ada = 36 }) --> {ada = 36}
--- local _, err = ages:validate({ Ada = 36 })
--- err --> "Ada: must match ^%l+$"
--- ```
---
--- # Raises
---
--- Raises if `key` or `value` is not a schema.
---
--- ```lua should-raise
--- schema.map("string", schema.integer())
--- ```
---@param key std.schema.Schema the schema of each key
---@param value std.schema.Schema the schema of each value
---@param opts? table `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of the map
function schema.map(key, value, opts)
  if not is_schema(key) or not is_schema(value) then error("bad arguments to 'schema.map' (schemas expected)", 2) end
  return new("map", check_opts(opts, "map"), function(s, v, path, errors)
    if type(v) ~= "table" then return fail(errors, path, message(s, "type", "must be a table")) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, key_less)
    local out = {}
    for _, k in ipairs(keys) do
      local p = key_path(path, k)
      local kk, key_ok = validate(key, k, p, errors)
      local vv, value_ok = validate(value, v[k], p, errors)
      if key_ok and value_ok then out[kk] = vv end
    end
    return out
  end)
end

-- --- combinators --------------------------------------------------------------

--- Returns `s`, but a missing value is accepted: its key is left out.
---
--- # Examples
---
--- ```lua
--- local settings = schema.table({ tls = schema.optional(schema.boolean()) })
--- settings:validate({}) --> {}
--- ```
---
--- # Raises
---
--- Raises if `s` is not a schema.
---
--- ```lua should-raise
--- schema.optional(true)
--- ```
---@param s std.schema.Schema the schema of the value when it is present
---@return std.schema.Schema schema the schema that accepts a missing value too
function schema.optional(s)
  if not is_schema(s) then error("bad argument #1 to 'schema.optional' (a schema expected)", 2) end
  local o = new("optional", { default = s.opts.default },
    function(_, v, path, errors) return s.run(s, v, path, errors) end)
  o.inner = s
  return o
end

--- Returns `s`, but the `null` value is accepted as it is.
---
--- # Examples
---
--- ```lua
--- local null = setmetatable({}, {})
--- local age = schema.nullable(schema.integer(), null)
--- age:validate(null) == null --> true
--- ```
---
--- # Raises
---
--- Raises if `s` is not a schema.
---
--- ```lua should-raise
--- schema.nullable(1, nil)
--- ```
---@param s std.schema.Schema the schema of the other values
---@param null any the value that stands for null, such as `json.null`
---@return std.schema.Schema schema the schema that accepts `null` too
function schema.nullable(s, null)
  if not is_schema(s) then error("bad argument #1 to 'schema.nullable' (a schema expected)", 2) end
  local n = new("nullable", s.opts, function(_, v, path, errors)
    if v == null then return v end
    return s.run(s, v, path, errors)
  end)
  n.inner = s
  return n
end

--- Returns a schema that accepts a value of the first alternative that accepts it.
---
--- # Examples
---
--- ```lua
--- local id = schema.union(schema.integer(), schema.string())
--- id:validate("A-7") --> "A-7"
--- local _, err = id:validate(true)
--- err --> "does not match any alternative"
--- ```
---
--- # Raises
---
--- Raises if an alternative is not a schema.
---
--- ```lua should-raise
--- schema.union(schema.integer(), 1)
--- ```
---@param ... std.schema.Schema the alternatives, tried in order
---@return std.schema.Schema schema the schema of any alternative
function schema.union(...)
  local alternatives = { ... }
  for i, a in ipairs(alternatives) do
    if not is_schema(a) then error(("bad argument #%d to 'schema.union' (a schema expected)"):format(i), 2) end
  end
  return new("union", {}, function(s, v, path, errors)
    for _, a in ipairs(alternatives) do
      local tried = {}
      local value = a.run(a, v, path, tried)
      if #tried == 0 then return value end
    end
    return fail(errors, path, message(s, "type", "does not match any alternative"))
  end)
end

--- Returns a schema that checks the value with `fn`.
---
--- `fn(value)` returns `true`, optionally with a value to keep, or `false`
--- and a message.
---
--- # Examples
---
--- ```lua
--- local even = schema.custom(function(v) return v % 2 == 0, "must be even" end)
--- local _, err = even:validate(3)
--- err --> "must be even"
--- ```
---
--- A check can also change the value:
---
--- ```lua
--- schema.custom(function(v) return true, v:upper() end):validate("a") --> "A"
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- schema.custom(true)
--- ```
---@param fn fun(value: any): boolean, any the check: `true` (and a value to keep), or `false` and a message
---@param message_text? string the error when `fn` gives no message
---@param opts? table `default`: the value when the key is missing; `messages`: texts by rule
---@return std.schema.Schema schema the schema of the check
function schema.custom(fn, message_text, opts)
  if type(fn) ~= "function" then error("bad argument #1 to 'schema.custom' (function expected)", 2) end
  return new("custom", check_opts(opts, "custom"), function(_, v, path, errors)
    local ok, extra = fn(v)
    if not ok then return fail(errors, path, extra or message_text or "is not valid") end
    if extra ~= nil then return extra end
    return v
  end)
end

-- --- validating -----------------------------------------------------------------

local function format(e)
  return e.path == "" and e.message or e.path .. ": " .. e.message
end

--- Validates `value` and returns a copy of it with the defaults filled in.
---
--- The input is not changed. Every error is collected, and the message is the
--- first one.
---
--- # Examples
---
--- ```lua
--- local port = schema.table({ port = schema.integer({ min = 1, default = 8080 }) })
--- port:validate({}) --> {port = 8080}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code, errors`:
---
---- `invalid`: `value` does not match the schema. `errors` lists every problem
---  as `{path, message, text}`, and `message` is the first one, with its path.
---
--- ```lua
--- local _, err, code, errors = schema.table({ port = schema.integer({ min = 1 }) }):validate({ port = 0 })
--- code --> "invalid"
--- err --> "port: must be an integer of at least 1"
--- errors[1].path --> "port"
--- ```
---@param value any the value to check
---@return any? value the copy, with the defaults filled in
---@return string? err the first error, with its path
---@return string? code a stable code (see Errors)
---@return {path: string, message: string}[]? errors every error, in order
function Schema:validate(value)
  local errors = {}
  local result = validate(self, value, "", errors)
  if #errors > 0 then
    for i, e in ipairs(errors) do errors[i] = { path = e.path, message = e.message, text = format(e) } end
    return nil, errors[1].text, "invalid", errors
  end
  return result
end

--- Validates `value` and returns the copy, or raises the first error.
---
--- Use it where a bad value is a bug, such as code that reads its own
--- configuration.
---
--- # Examples
---
--- ```lua
--- schema.string():check("ok") --> "ok"
--- ```
---
--- # Raises
---
--- Raises the first error of `value`, with its path.
---
--- ```lua should-raise
--- schema.string():check(1)
--- ```
---@param value any the value to check
---@return any value the copy, with the defaults filled in
function Schema:check(value)
  local result, err = self:validate(value)
  if err then error(err, 2) end
  return result
end

return schema

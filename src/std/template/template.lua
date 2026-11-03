-- Renders text and HTML templates: Lua code between `<% %>` tags, with the
-- values of a table as its variables.
--
-- [`render`] is the shortest way: it compiles a template once and renders it
-- with a table of data. [`compile`] returns a function that renders the same
-- template many times, and [`compile_file`] reads a template from a file. A
-- value written with `<%= %>` is escaped for HTML, unless it came from `raw`.
--
-- # Examples
--
-- ```lua
-- template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
-- ```
--
-- # Topics
--
-- ## Rendering
-- - [`render`]
-- - [`compile`]
-- - [`compile_file`]
--
-- ## Inspecting
-- - [`to_lua`]

-- (Developer notes: the tags are translated to Lua by internal/translate.lua;
-- the native core src/std/template/native.c (@std.template.native) lists the
-- globals a chunk uses. internals/specs/std-template.md.)

local fs = require("@std.fs")
local path = require("@std.path")
local translate = require("@std.template.internal.translate")
local core = require("@std.template.native")

---@class std.template
local template = {}

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local ESCAPE = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }

local function escape_html(s)
  return (s:gsub("[&<>\"']", ESCAPE))
end

-- A value `raw` marked as safe: written without escaping.
local RAW = { __tostring = function(self) return self[1] end }

local function raw(s)
  if getmetatable(s) == RAW then return s end
  return setmetatable({ s == nil and "" or tostring(s) }, RAW)
end

-- What every template sees after its data, the helpers and the template
-- functions.
local STDLIB = {
  ipairs = ipairs,
  pairs = pairs,
  next = next,
  select = select,
  tostring = tostring,
  tonumber = tonumber,
  type = type,
  error = error,
  assert = assert,
  pcall = pcall,
  unpack = unpack,
  string = string,
  table = table,
  math = math,
  os = { date = os.date, time = os.time },
}

-- The template functions every render defines (see run).
local FUNCTIONS = { include = true, layout = true, escape = true, raw = true }

-- Compiles a template of `family` (the options and the cache shared by a
-- template and the ones it includes). Returns the compiled template
-- `{name, chunk}`, or nil, message, code.
local function compile_in(family, source, name)
  local translated, terr = translate.chunk(source, name)
  if not translated then return nil, terr, "invalid" end
  local code, decl = translated.code, translated.decl
  for _, helper in ipairs(decl.helpers) do
    if family.helpers[helper.name] == nil then
      return nil, ("%s:%d: helper '%s' is not given (opts.helpers)"):format(name, helper.line, helper.name), "invalid"
    end
  end
  local chunk, err = loadstring(code, "@" .. name)
  if not chunk then return nil, err, "invalid" end
  -- With declared inputs, every other global is a typo: found on the
  -- bytecode, before anything renders.
  if #decl.params > 0 then
    local uses = core.globals(chunk)
    for i, use in ipairs(uses) do use.index = i end
    table.sort(uses, function(a, b)
      if a.line ~= b.line then return a.line < b.line end
      return a.index < b.index
    end)
    for _, use in ipairs(uses) do
      if use.set then
        return nil, ("%s:%d: assignment to global '%s' (declare it with local)"):format(name, use.line, use.name),
          "invalid"
      end
      if STDLIB[use.name] == nil and FUNCTIONS[use.name] == nil and family.helpers[use.name] == nil then
        return nil, ("%s:%d: unknown name '%s'"):format(name, use.line, use.name), "invalid"
      end
    end
  end
  return { name = name, chunk = chunk, family = family }
end

-- `name` as seen from the template `from`: relative names are relative to
-- its directory.
local function resolve(from, name)
  if path.is_absolute(name) then return path.normalize(name) end
  local dir = path.dirname(from)
  if dir == "." or dir == "" then return path.normalize(name) end
  return path.normalize(path.join(dir, name))
end

local run

-- The compiled template `name` (relative to `from`) of a family; raises at
-- the caller's caller (the template line that asked for it).
local function load_template(family, from, name, what)
  check_string(name, 1, what)
  local full = resolve(from, name)
  local compiled = family.cache[full]
  if not compiled then
    local source, err = family.loader(full)
    if type(source) ~= "string" then
      error(("%s '%s': %s"):format(what, name, tostring(err or "not found")), 3)
    end
    compiled, err = compile_in(family, source, full)
    if not compiled then error(err, 0) end
    family.cache[full] = compiled
  end
  return compiled
end

-- Renders a compiled template with `data`. `stack` holds the names being
-- rendered, for cycles.
function run(compiled, data, stack)
  for i = 1, #stack do
    if stack[i] == compiled.name then
      local chain = {}
      for j = i, #stack do chain[#chain + 1] = stack[j] end
      chain[#chain + 1] = compiled.name
      error("include cycle: " .. table.concat(chain, " -> "), 3)
    end
  end
  stack[#stack + 1] = compiled.name
  local family = compiled.family
  local escape = family.escape
  local buf, n = {}, 0
  local function put(s)
    n = n + 1
    buf[n] = s
  end
  local function put_escaped(v)
    if v == nil then return end
    if type(v) == "string" then
      n = n + 1
      buf[n] = escape(v)
    elseif getmetatable(v) == RAW then
      n = n + 1
      buf[n] = v[1]
    else
      n = n + 1
      buf[n] = escape(tostring(v))
    end
  end
  local function put_raw(v)
    if v == nil then return end
    n = n + 1
    buf[n] = getmetatable(v) == RAW and v[1] or tostring(v)
  end
  local layout
  local functions = {
    escape = function(s) return escape(tostring(s)) end,
    raw = raw,
    include = function(name, include_data)
      local other = load_template(family, compiled.name, name, "include")
      put(run(other, include_data or data, stack))
    end,
    layout = function(name, layout_data)
      if layout then error("layout already set: " .. layout.name, 2) end
      layout = {
        name = name,
        template = load_template(family, compiled.name, name, "layout"),
        data = layout_data or data,
      }
    end,
  }
  local helpers = family.helpers
  local env = setmetatable({}, {
    __index = function(_, key)
      local v = data[key]
      if v ~= nil then return v end
      v = helpers[key]
      if v ~= nil then return v end
      v = functions[key]
      if v ~= nil then return v end
      return STDLIB[key]
    end,
  })
  -- The chunk is shared by every render of the template: its environment
  -- is set for this render and restored after, also when it raises.
  local chunk = compiled.chunk
  local previous = getfenv(chunk)
  setfenv(chunk, env)
  local ok, err = pcall(chunk, put, put_escaped, put_raw, data, functions, helpers)
  setfenv(chunk, previous)
  stack[#stack] = nil
  if not ok then error(err, 0) end
  local output = table.concat(buf, "", 1, n)
  if layout then
    local layout_data = setmetatable({ content = raw(output) }, { __index = layout.data })
    return run(layout.template, layout_data, stack)
  end
  return output
end

local function file_loader(name)
  return fs.read(name)
end

local function family_of(opts, func)
  if opts ~= nil and type(opts) ~= "table" then
    error(("bad argument #2 to '%s' (table expected, got %s)"):format(func, type(opts)), 3)
  end
  opts = opts or {}
  for _, key in ipairs({ "escape", "loader" }) do
    if opts[key] ~= nil and type(opts[key]) ~= "function" then
      error(("%s: opts.%s must be a function"):format(func, key), 3)
    end
  end
  if opts.helpers ~= nil and type(opts.helpers) ~= "table" then
    error(func .. ": opts.helpers must be a table", 3)
  end
  if opts.name ~= nil then check_string(opts.name, 2, func) end
  return {
    escape = opts.escape or escape_html,
    loader = opts.loader or file_loader,
    helpers = opts.helpers or {},
    cache = {},
  }
end

-- The render function of a compiled template.
local function renderer(compiled)
  return function(data)
    if data == nil then data = {} end
    if type(data) ~= "table" then
      error(("bad argument #1 to 'render' (table expected, got %s)"):format(type(data)), 2)
    end
    return run(compiled, data, {})
  end
end

--- Compiles a template into a function that renders it with a table of data.
---
--- A syntax error is returned as `nil, message, code`. The message names the
--- template and the line. An error while rendering raises, with the same
--- position.
---
--- # Examples
---
--- ```lua
--- ---@type fun(data: {name: string}): string
--- local hello = assert(template.compile("Hello, <%= name %>!"))
--- hello({ name = "<b>world</b>" }) --> "Hello, &lt;b&gt;world&lt;/b&gt;!"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the template has a syntax error, or uses a helper that
---   `opts.helpers` does not give.
---
--- ```lua
--- local render, message, code = template.compile("<% if %>")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `source` is not a string.
---
--- ```lua should-raise
--- template.compile(1)
--- ```
---@param source string the template text
---@param opts? std.template.options how to compile it
---@return (fun(data?: table): string)? render the function that renders the template
---@return string? err why the template cannot be compiled, with its name and line
---@return string? code a stable code (see Errors)
function template.compile(source, opts)
  check_string(source, 1, "compile")
  local family = family_of(opts, "compile")
  local name = opts and opts.name or "template"
  local compiled, err, code = compile_in(family, source, name)
  if not compiled then return nil, err, code end
  family.cache[path.normalize(name)] = compiled
  return renderer(compiled)
end

--- Reads a template file with `@std.fs` and compiles it. The path of the file is
--- the template's name, and the `include` and `layout` names in it are relative
--- to the file's directory.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- # assert(fs.write("page.lt", "<%= title %>"))
--- local page = assert(template.compile_file("page.lt"))
--- page({ title = "Menu" }) --> "Menu"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the file cannot be read.
--- - `invalid`: the template has a syntax error.
---
--- ```lua
--- local render, message, code = template.compile_file("missing.lt")
--- code --> "not_found"
--- ```
---
--- # Raises
---
--- Raises if `file` is not a string.
---
--- ```lua should-raise
--- template.compile_file(nil)
--- ```
---@param file string the path of the template
---@param opts? std.template.options how to compile it
---@return (fun(data?: table): string)? render the function that renders the template
---@return string? err why the file cannot be read or compiled
---@return string? code a stable code (see Errors)
function template.compile_file(file, opts)
  check_string(file, 1, "compile_file")
  local family = family_of(opts, "compile_file")
  local source, err, code = family.loader(file)
  if type(source) ~= "string" then return nil, err, code end
  local name = opts and opts.name or file
  local compiled
  compiled, err, code = compile_in(family, source, name)
  if not compiled then return nil, err, code end
  family.cache[path.normalize(name)] = compiled
  return renderer(compiled)
end

-- Compiled templates of `template.render`, by options (weak) then source.
local cache = setmetatable({}, { __mode = "k" })
local NO_OPTIONS = {}

--- Compiles `source`, once for each source and options, and renders it with
--- `data`.
---
--- # Examples
---
--- ```lua
--- template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
--- ```
---
--- With `escape`, the values are written by a function of your own:
---
--- ```lua
--- template.render("<%= x %>", { x = "a&b" }, { escape = function(s) return s:upper() end }) --> "A&B"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the template has a syntax error.
---
--- ```lua
--- local output, message, code = template.render("<% if %>")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `source` is not a string, or `data` is not a table.
---
--- ```lua should-raise
--- template.render("<%= x %>", 1)
--- ```
---@param source string the template text
---@param data? table the values the template sees; empty when omitted
---@param opts? std.template.options how to compile it
---@return string? output the rendered text
---@return string? err why the template cannot be compiled, with its name and line
---@return string? code a stable code (see Errors)
function template.render(source, data, opts)
  check_string(source, 1, "render")
  local by_source = cache[opts or NO_OPTIONS]
  if not by_source then
    by_source = {}
    cache[opts or NO_OPTIONS] = by_source
  end
  local fn = by_source[source]
  if not fn then
    local err, code
    fn, err, code = template.compile(source, opts)
    if not fn then return nil, err, code end
    by_source[source] = fn
  end
  return fn(data)
end

--- Returns the Lua code that `source` compiles to, line for line. Declared
--- inputs become locals with types for LuaLS. It is for reading what a template
--- becomes, and for editors.
---
--- # Examples
---
--- ```lua
--- type(template.to_lua("Hi <%= name %>")) --> "string"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: a tag is not closed, such as `<%= name`.
---
--- ```lua
--- local code, message, error_code = template.to_lua("Hi <%= name")
--- error_code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `source` is not a string.
---
--- ```lua should-raise
--- template.to_lua(1)
--- ```
---@param source string the template text
---@param opts? std.template.options only `name` is used
---@return string? code the Lua code
---@return string? err why the template has a syntax error
---@return string? code a stable error code (see Errors)
function template.to_lua(source, opts)
  check_string(source, 1, "to_lua")
  family_of(opts, "to_lua")
  local translated, err = translate.chunk(source, opts and opts.name or "template")
  if not translated then return nil, err, "invalid" end
  return translated.code
end

--- A value written without escaping: what `raw` makes inside a template.
---
--- # Examples
---
--- ```lua
--- template.render("<%= raw(html) %>", { html = "<i>x</i>" }) --> "<i>x</i>"
--- ```
---@class std.template.raw

--- The options of the functions of this module: how a template is named,
--- escaped, given helpers and loaded.
---
--- # Examples
---
--- ```lua
--- template.render("<%= x %>", { x = "a&b" }, { escape = function(s) return s:upper() end }) --> "A&B"
--- ```
---@class std.template.options
---@field name? string the template's name in errors; `"template"` by default
--- Writes each value that `<%= %>` shows, in place of the HTML escaping, which
--- escapes `&`, `<`, `>`, `"` and `'`.
---
--- # Examples
---
--- ```lua
--- template.render("<%= x %>", { x = "a&b" }, { escape = function(s) return s:upper() end }) --> "A&B"
--- ```
---@field escape? fun(s: string): string replaces the HTML escaping, for other output
--- Gives the source of a template that `include` or `layout` names: files, by default.
---
--- # Examples
---
--- ```lua
--- template.render("<%= include('part') %>", {}, { loader = function(name) return "[" .. name .. "]" end }) --> "[part]"
--- ```
---@field loader? fun(name: string): string?, string? the source of a template named by `include` or `layout`; files by default
---@field helpers? table<string, any> extra names the template sees

return template

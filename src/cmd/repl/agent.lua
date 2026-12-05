-- The REPL's agent: the code that runs inside the box, beside the person's (internals/specs/luna-repl.md).
-- The editor and luna's own code run outside the box; what must touch the person's values runs here, and
-- only data comes out: an entry runs (with the session's locals, `_` and `_1`…), its results are inspected
-- here (a function or a userdata cannot cross), a top-level @std.async task is waited, and the names for
-- completion are read without calling a function.
--
-- `agent.source` is the text the box loads; `agent.load(box)` returns its functions as a table:
--   run(code, declare, opts) -> {values = {{text, rows?}, …}} | {syntax = message}
--   names(path)              -> {{name, kind}, …}, sorted
local agent = {}

agent.chunkname = "=repl.agent"

agent.source = [==[
local fmt = require("@std.fmt")

local globals = _G
-- The box's own string library, before any of the person's code can change its metatable.
local real_string = globals.string
local real_find = real_string.find
local locals, declared = {}, {}
-- What an entry that is running declared, to undo it if the entry fails (see `settle`).
local pending
-- The environment of the entries: a name a session's `local` declared is read and written in `locals`, any
-- other is the box's global. Code loaded from files never sees `locals`: it runs with the globals.
local env = setmetatable({}, {
  __index = function(_, key)
    if declared[key] then return locals[key] end
    return globals[key]
  end,
  __newindex = function(_, key, value)
    if declared[key] then locals[key] = value else globals[key] = value end
  end,
})

local function is_task(value)
  local async = package.loaded["@std.async"]
  if not async or type(value) ~= "table" then return false end
  local meta = getmetatable(value)
  return meta ~= nil and meta == getmetatable(async._main())
end

local function pass(...)
  return ...
end

local function pack(...)
  return { n = select("#", ...), ... }
end

local function scalar(value)
  local kind = type(value)
  return kind == "string" or kind == "number" or kind == "boolean"
end

-- The rows of a list of 2 to 200 records with the same string keys and plain values (a header, then the
-- cells as text), or nil.
local function records(value)
  if type(value) ~= "table" or getmetatable(value) ~= nil then return nil end
  local n = #value
  if n < 2 or n > 200 then return nil end
  local count = 0
  for _ in pairs(value) do count = count + 1 end
  if count ~= n then return nil end
  local keys
  for i = 1, n do
    local row = value[i]
    if type(row) ~= "table" or getmetatable(row) ~= nil then return nil end
    local list = {}
    for key, cell in pairs(row) do
      if type(key) ~= "string" or not scalar(cell) then return nil end
      list[#list + 1] = key
    end
    if #list == 0 then return nil end
    table.sort(list)
    if keys == nil then
      keys = list
    else
      if #keys ~= #list then return nil end
      for j = 1, #keys do
        if keys[j] ~= list[j] then return nil end
      end
    end
  end
  local function text(cell)
    return (tostring(cell):gsub("%c", function(c) return ("\\x%02X"):format(c:byte()) end))
  end
  local rows = { {} }
  for j, key in ipairs(keys) do rows[1][j] = text(key) end
  for i = 1, n do
    local row = {}
    for j, key in ipairs(keys) do row[j] = text(value[i][key]) end
    rows[i + 1] = row
  end
  return rows
end

-- The modules the session required, by the table each gave (`@std.fs`): the box's `package.loaded` cannot be
-- listed, so `require` is wrapped to remember what it returned. A module required by other names keeps the
-- first, `@std.` ones first.
local modules = setmetatable({}, { __mode = "k" })
local real_require = globals.require

if real_require then
  globals.require = function(name)
    local value = real_require(name, 1) -- (1: an error names the caller's line, not this one)
    if type(name) == "string" and type(value) == "table" then
      local full = name:sub(1, 4) == "std." and "@" .. name or name
      local known = modules[value]
      if known == nil or (full:sub(1, 5) == "@std." and known:sub(1, 5) ~= "@std.") then modules[value] = full end
    end
    return value
  end
end

local function module_name(value)
  return modules[value]
end

-- The qualified name of a function that is a field of a module the session required (`@std.fs.read`), or nil.
local function function_name(value)
  local best
  for loaded, name in next, modules do
    for key, item in next, loaded do
      if rawequal(item, value) and type(key) == "string" then
        local candidate = name .. "." .. key
        if best == nil or (name:sub(1, 5) == "@std." and best:sub(1, 5) ~= "@std.") then best = candidate end
      end
    end
  end
  return best
end

local function show(value, opts)
  if type(value) == "function" then return { text = tostring(value), name = function_name(value) } end
  return {
    text = fmt.inspect(value, { depth = 4, max_items = 100, color = opts.color }),
    rows = records(value),
  }
end

local last = 0

local function remember(results)
  if results.n == 0 then return end
  for i = results.n + 1, last do globals["_" .. i] = nil end
  for i = 1, results.n do globals["_" .. i] = results[i] end
  globals._ = results[1]
  last = results.n
end

-- What the person's code writes while the editor is on screen. `print` and `io.write` of the session are
-- wrapped: the first output after `arm(up)` first erases the editor (the cursor is `up` rows below its first
-- row), so what the code prints lands where the editor was, and the editor is drawn again below it.
local out = { up = nil, watching = false, printed = false, last = nil }
local stdout = globals.io and globals.io.stdout

local function before()
  out.printed = true
  if out.up then
    stdout:write(out.up > 0 and ("\27[%dA\r\27[J"):format(out.up) or "\r\27[J")
    out.up = nil
  end
end

local function after(last)
  if last and last ~= "" then out.last = last:sub(-1) end
  if out.watching then stdout:flush() end
end

if stdout then
  globals.print = function(...)
    before()
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    stdout:write(table.concat(parts, "\t"), "\n")
    after("\n")
  end
  globals.io.write = function(...)
    before()
    local last
    for i = 1, select("#", ...) do
      local value = select(i, ...)
      if type(value) == "string" or type(value) == "number" then last = tostring(value) end
    end
    local file = stdout:write(...)
    after(last)
    return file
  end
end

local api = {}

-- Runs an entry: `code` is the entry as it is to run (the REPL has rewritten its locals), `declare` the
-- names its top-level locals made. A failure is an error of the call, with its traceback.
function api.run(code, declare, opts)
  api.settle()
  local fn, message
  if opts.expression then
    -- The values go through a function the chunk is given, so the call is not a tail call and the traceback
    -- keeps its frame; the line break keeps a trailing comment from eating the parenthesis. The entry's own
    -- `...` is the inner function's, empty.
    local wrapper = loadstring("local _REPL_PASS = ...; return (function(...) return _REPL_PASS(" .. code .. "\n) end)()",
      "=repl")
    if wrapper then
      setfenv(wrapper, env)
      fn = function() return wrapper(pass) end
    else
      fn, message = loadstring("return " .. code, "=repl")
      if fn then setfenv(fn, env) end
    end
  else
    fn, message = loadstring(code, "=repl")
    if fn then setfenv(fn, env) end
  end
  if not fn then return { syntax = message } end
  -- A name declared here is the global it shadows until the entry assigns it (`local print = print`), and an
  -- entry that fails declares nothing: what was declared is undone by the next call (the error's traceback
  -- is made where it was raised, so the entry is not run under a pcall).
  local before = {}
  for _, name in ipairs(declare) do
    if before[name] == nil then
      before[name] = { declared = declared[name], value = locals[name] }
      if not declared[name] then locals[name] = globals[name] end
      declared[name] = true
    end
  end
  pending = next(before) ~= nil and before or nil
  local results = pack(fn())
  if results.n > 0 and is_task(results[1]) then results = pack(results[1]:wait()) end
  pending = nil
  remember(results)
  local values = {}
  for i = 1, results.n do values[i] = show(results[i], opts) end
  return { values = values }
end

---Undoes what the last entry declared when it failed (its names go back to what they were).
function api.settle()
  if pending == nil then return end
  for name, was in pairs(pending) do
    declared[name], locals[name] = was.declared, was.value
  end
  pending = nil
end

-- The editor's: it is on screen with its cursor `up` rows below its first row (`arm`), or gone (`disarm`).
function api.arm(up)
  out.up, out.watching = up, true
end

function api.disarm()
  out.up, out.watching = nil, false
end

-- What happened since the last call: did the code write, the last byte it wrote, how many tasks are alive.
function api.status()
  local async = package.loaded["@std.async"]
  local status = { printed = out.printed, last = out.last, alive = async and #async.tasks() or 0 }
  out.printed, out.last = false, nil
  return status
end

-- The string keys of the value a path names (`{}` is the session's names): found with rawget and next, a
-- table's __index followed when it is a table, no function ever called.
local MAX_NAMES = 2000

local function lookup(value, key)
  local kind = type(value)
  if kind == "string" then return rawget(real_string, key) end
  for _ = 1, 8 do
    if type(value) ~= "table" then return nil end
    local found = rawget(value, key)
    if found ~= nil then return found end
    local meta = getmetatable(value)
    local index = type(meta) == "table" and rawget(meta, "__index")
    if type(index) ~= "table" then return nil end
    value = index
  end
end

-- The value a path names (`{"fs", "read"}`): the first name is a session local or a global, the rest are fields.
local function resolve(path)
  local first = path[1]
  local value
  if declared[first] then value = locals[first] else value = rawget(globals, first) end
  for i = 2, #path do
    value = lookup(value, path[i])
  end
  return value
end

---The documented name of the value at `path`: a loaded module (`@std.fs`), a function that is a field of one
---(`@std.fs.read`), or nil.
function api.qualify(path)
  api.settle()
  if #path == 0 then return nil end
  local value = resolve(path)
  if type(value) == "table" then return module_name(value) end
  if type(value) ~= "function" then return nil end
  if #path >= 2 then
    local parent = {}
    for i = 1, #path - 1 do parent[i] = path[i] end
    local owner = resolve(parent)
    owner = type(owner) == "table" and module_name(owner) or nil
    if owner then return owner .. "." .. path[#path] end
  end
  return function_name(value)
end

-- A name worth offering is one that can be typed after a dot: a name with a control character in it would
-- write to the terminal when the menu is drawn.
local function identifier(key)
  return real_find(key, "^[%a_][%w_]*$") ~= nil
end

function api.names(path)
  api.settle()
  local value
  if #path > 0 then
    value = resolve(path)
    if value == nil then return {} end
  end
  local out, seen = {}, {}
  local function add(table_)
    local count = 0
    for key, item in next, table_ do
      if type(key) == "string" and identifier(key) and not seen[key] then
        seen[key] = true
        out[#out + 1] = { name = key, kind = type(item) }
        count = count + 1
        if #out >= MAX_NAMES then return end
      end
    end
  end
  if #path == 0 then
    for key in next, declared do
      seen[key] = true
      out[#out + 1] = { name = key, kind = type(locals[key]) }
    end
    add(globals)
  else
    local current = value
    if type(current) == "string" then current = real_string end
    for _ = 1, 8 do
      if type(current) ~= "table" then break end
      add(current)
      local meta = getmetatable(current)
      local index = type(meta) == "table" and rawget(meta, "__index")
      if type(index) ~= "table" then break end
      current = index
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Modules the build script generated (`{name, file}`): found by `require` as the chunk `@build/<name>.lua`,
-- as `luna run` finds them (luna.cmd.build.inject).
function api.modules(list)
  for _, module in ipairs(list) do
    package.preload[module.name] = function(...)
      local handle, message = io.open(module.file, "rb")
      if not handle then error(message, 0) end
      local source = handle:read("*a")
      handle:close()
      local chunk, failure = loadstring(source, "@build/" .. module.name:gsub("%.", "/") .. ".lua")
      if not chunk then error(failure, 0) end
      return chunk(...)
    end
  end
end

-- Runs a file's text as a chunk of its own, with the session's globals (its locals stay its own).
function api.load(text, chunkname, args)
  local fn, message = loadstring(text, chunkname)
  if not fn then return { syntax = message } end
  fn(unpack(args or {}))
  return { loaded = true }
end

-- Forgets the loaded modules in `list` (and returns which were loaded), so the next `require` runs them again.
function api.reload(list)
  local done = {}
  for _, name in ipairs(list) do
    if package.loaded[name] ~= nil then
      package.loaded[name] = nil
      done[#done + 1] = name
    end
  end
  return done
end

return api
]==]

---Loads the agent into `box` and returns its functions (`run`, `names`).
---@param box std.sandbox.Box
---@return table? api
---@return string? message
---@return string? code
function agent.load(box)
  local loader, message, code = box:load(agent.source, agent.chunkname)
  if not loader then return nil, message, code end
  return loader()
end

return agent

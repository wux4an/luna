-- What runs inside a box, once, when it is made (internal: @std.sandbox sends it as bytecode to the new
-- state, so the function below uses no upvalues). It builds the globals the person's code sees (they are
-- not the state's real globals, which @std's own modules keep using), the limited `require` and the
-- dispatcher that every call of the box goes through. Spec: internals/specs/std-sandbox.md.

---@param opts {std: string[]?, internal: string[]?, path: boolean, os: boolean}
---@return function dispatch the entry of every call: dispatch(op, ...)
---@return function handler the message handler of a failed call
local function boot(opts)
  -- The state's real globals: @std's modules run with them. Everything below is the person's view.
  local G = _G
  local registry = debug.getregistry()
  local real_require = G.require
  local real_loaded = G.package.loaded
  local type, error, setmetatable, getmetatable = type, error, setmetatable, getmetatable
  local real_getfenv, real_setfenv, real_loadstring, real_load = getfenv, setfenv, loadstring, load
  local traceback, getinfo = debug.traceback, debug.getinfo
  local short_src = getinfo(1, "S").short_src

  local E = {}

  for _, name in ipairs({ "assert", "collectgarbage", "error", "gcinfo", "getmetatable", "ipairs", "next",
    "pairs", "pcall", "print", "rawequal", "rawget", "rawset", "select", "setmetatable", "tonumber", "tostring",
    "type", "unpack", "xpcall", "_VERSION" }) do
    E[name] = G[name]
  end
  E._G = E

  -- A Lua finalizer runs with the debug hooks off (Lua 5.1 stops them during `__gc`): one that loops can
  -- never be stopped. A box therefore cannot make one: no `newproxy`, and no way to a userdata's metatable
  -- (the files' own metatable is its `__index`, so it is given a table of methods instead).
  if G.io and G.io.stdout then
    local mt = getmetatable(G.io.stdout)
    if type(mt) == "table" then
      local methods = {}
      for key, value in pairs(mt) do
        if type(key) == "string" and key:sub(1, 2) ~= "__" then methods[key] = value end
      end
      mt.__index = methods
      mt.__metatable = false
    end
  end

  E.getmetatable = function(value)
    if type(value) == "userdata" then return nil end
    return getmetatable(value)
  end

  local function copy(t, skip)
    local out = {}
    for k, v in pairs(t) do
      if not (skip and skip[k]) then out[k] = v end
    end
    return out
  end

  -- The libraries are copies: changing one inside the box does not change what @std's modules use.
  E.string = copy(G.string, { dump = true })
  E.table = copy(G.table)
  E.math = copy(G.math)
  E.coroutine = copy(G.coroutine)
  getmetatable("").__index = E.string

  if opts.os then
    E.os = copy(G.os, { exit = true, execute = true })
    E.io = copy(G.io, { popen = true })
  end

  -- Chunks: code only, never bytecode (a malformed chunk can crash the VM), with the person's globals.
  local function refuse_bytecode(text)
    return type(text) == "string" and text:byte(1) == 27
  end

  local BYTECODE = "attempt to load a binary chunk"

  local function compile(code, name)
    if refuse_bytecode(code) then return nil, BYTECODE end
    local fn, message = real_loadstring(code, name)
    if not fn then return nil, message end
    real_setfenv(fn, E)
    return fn
  end

  E.loadstring = function(code, name)
    if type(code) ~= "string" then error("bad argument #1 to 'loadstring' (string expected, got " .. type(code) .. ")", 2) end
    return compile(code, name)
  end

  E.load = function(reader, name)
    if type(reader) ~= "function" then
      error("bad argument #1 to 'load' (function expected, got " .. type(reader) .. ")",
        2)
    end
    local first, refused = true, false
    local fn, message = real_load(function()
      local piece = reader()
      if first and piece ~= nil and piece ~= "" then
        first = false
        if refuse_bytecode(piece) then
          refused = true
          return nil
        end
      end
      return piece
    end, name)
    if refused then return nil, BYTECODE end
    if not fn then return nil, message end
    real_setfenv(fn, E)
    return fn
  end

  -- Environments: the real globals are not reachable through getfenv, and setfenv cannot change a function
  -- that is not the person's own. Level 0 (the thread's globals) is not the person's.
  local function level(f)
    if type(f) == "number" and f > 0 then return f + 1 end
    return f
  end

  -- The environment of a level or a function, with the errors of the box's own getfenv: the real one would
  -- name `real_getfenv` and this file.
  local function environment_of(name, f)
    local kind = type(f)
    if kind ~= "number" and kind ~= "function" then
      error(("bad argument #1 to '%s' (number expected, got %s)"):format(name, kind), 3)
    end
    if kind == "number" and (f ~= f or f < 0) then
      error(("bad argument #1 to '%s' (level must be non-negative)"):format(name), 3)
    end
    local ok, env = pcall(real_getfenv, level(f))
    if not ok then error(("bad argument #1 to '%s' (invalid level)"):format(name), 3) end
    return env
  end

  E.getfenv = function(f)
    if f == nil then f = 1 end
    if f == 0 then return E end
    local env = environment_of("getfenv", f)
    if env == G then return E end
    return env
  end

  E.setfenv = function(f, env)
    if f == 0 then error("cannot change the globals of the box's thread", 2) end
    if environment_of("setfenv", f) == G then error("cannot change the environment of a library function", 2) end
    local ok, result = pcall(real_setfenv, level(f), env)
    if not ok then error("'setfenv' cannot change the environment of the given object", 2) end
    return result
  end

  -- require ---------------------------------------------------------------------------------------

  local std_set
  if opts.std then
    std_set = {}
    for _, name in ipairs(opts.std) do
      std_set[(name:gsub("^@?std%.", ""))] = true
    end
  end

  -- A core (`@std.x.native`, `@std.x.native.y`) or an internal part (`@std.x.internal.y`).
  local function is_internal(name)
    local dotted = "." .. name .. "."
    return dotted:find("%.native%.") ~= nil or dotted:find("%.internal%.") ~= nil
  end

  local function std_name(name)
    if name:sub(1, 4) == "std." then return "@" .. name end
    return name
  end

  local internal_set = {}
  for _, name in ipairs(opts.internal or {}) do internal_set[(name:gsub("^@?std%.", ""))] = true end

  local function allowed(name)
    if internal_set[name:match("^@std%.(.+)$") or ""] then return true end
    local top = name:match("^@std%.([^.]+)")
    if not top or is_internal(name) then return false end
    return std_set == nil or std_set[top] == true
  end

  local disk = {} -- modules found on the program's path (path = true), by name
  local loading = {}
  local preload = {}

  -- A wrapper of `require` (the REPL's agent) calls it with a second argument, 1: its own frame is not the
  -- place the error names, the caller's is.
  local extra = 0

  -- Lua's own words for a module that is not there; the places looked at come after.
  local function missing(name, tried)
    error(("module '%s' not found:\n\tno field package.preload['%s']%s"):format(name, name, tried or ""), 3 + extra)
  end

  -- What the `std` list (or the name) does not give.
  local function refused(name)
    error(("module '%s' not found: the sandbox does not allow it"):format(name), 3 + extra)
  end

  -- `@std.` and names of letters, digits and underscores joined by dots: no path, no empty part.
  local function std_form(name)
    for part in (name:sub(6) .. "."):gmatch("([^.]*)%.") do
      if not part:find("^[%w_]+$") then return false end
    end
    return true
  end

  local function relative_to_root(path)
    local root = registry["luna.root"]
    if type(root) ~= "string" then return path end
    if root == "/" then return path:sub(1, 1) == "/" and path:sub(2) or path end
    if path:sub(1, #root + 1) == root .. "/" then return path:sub(#root + 2) end
    return path
  end

  -- package.loaders[2] for the box: the file is read here as text and compiled from that very text, so what is
  -- checked is what loads (a file of bytecode is refused). Returns the loader, or nil and the places tried.
  local function search_path(name)
    local module = (name:gsub("%.", "/"))
    local tried = {}
    for template in tostring(G.package.path):gmatch("[^;]+") do
      local file = (template:gsub("%?", function() return module end))
      local handle = G.io.open(file, "rb")
      local text = handle and handle:read("*a")
      if handle then handle:close() end
      if text then
        if refuse_bytecode(text) then
          error(("error loading module '%s' from file '%s':\n\t%s"):format(name, file, BYTECODE), 3 + extra)
        end
        if text:sub(1, 1) == "#" then text = "--" .. text end
        local fn, message = real_loadstring(text, "@" .. relative_to_root(file))
        if not fn then
          error(("error loading module '%s' from file '%s':\n\t%s"):format(name, file, message), 3 + extra)
        end
        real_setfenv(fn, E)
        return fn
      end
      tried[#tried + 1] = ("\n\tno file '%s'"):format(file)
    end
    return nil, table.concat(tried)
  end

  E.require = function(name, skip)
    extra = skip == 1 and 1 or 0
    if type(name) ~= "string" then
      error("bad argument #1 to 'require' (string expected, got " .. type(name) .. ")", 2 + extra)
    end
    local full = std_name(name)
    if full:sub(1, 5) == "@std." then
      if not std_form(full) or not allowed(full) then refused(name) end
      if real_loaded[full] == nil and G.package.preload[full] == nil then missing(name) end
      return real_require(full)
    end
    if disk[name] ~= nil then return disk[name] end
    if loading[name] then error("loop or previous error loading module '" .. name .. "'", 2 + extra) end
    local loader = preload[name]
    local tried = nil
    if loader == nil and opts.path then loader, tried = search_path(name) end
    if loader == nil then missing(name, tried) end
    loading[name] = true
    local ok, result = pcall(loader, name)
    loading[name] = nil
    if not ok then error(result, 0) end
    if result == nil then result = true end
    disk[name] = result
    return result
  end

  local view = setmetatable({}, {
    __index = function(_, key)
      if type(key) ~= "string" then return nil end
      local full = std_name(key)
      if full:sub(1, 5) == "@std." then
        if allowed(full) then return real_loaded[full] end
        return nil
      end
      local value = disk[key]
      return value
    end,
    __newindex = function(_, key, value)
      if type(key) == "string" then disk[key] = value end
    end,
    __metatable = false,
  })
  E.package = { loaded = view, preload = preload, path = opts.path and G.package.path or "" }

  -- Errors and calls ------------------------------------------------------------------------------

  -- The message handler of a call: a string gets a traceback of the person's frames only (not this
  -- chunk's nor the host's); a table or a value that can cross stays as it is.
  local function handler(err)
    if err == registry["luna.cancel"] then return err end
    local kind = type(err)
    if kind == "string" then
      local lines = {}
      for line in traceback(err, 2):gmatch("[^\n]+") do
        if #lines == 0 or not line:find(short_src, 1, true) then lines[#lines + 1] = line end
      end
      while #lines > 1 and (lines[#lines] == "\t[C]: ?" or lines[#lines] == "\t(tail call): ?") do
        lines[#lines] = nil
      end
      return table.concat(lines, "\n")
    end
    if kind == "table" or kind == "number" or kind == "boolean" or kind == "nil" then return err end
    return tostring(err)
  end

  local ops = {}

  function ops.run(code, name, ...)
    local fn, message = compile(code, name)
    if not fn then return "syntax", message end
    return "ok", fn(...)
  end

  function ops.load(code, name)
    local fn, message = compile(code, name)
    if not fn then return "syntax", message end
    return "ok", fn
  end

  function ops.fn(fn, ...)
    return "ok", fn(...)
  end

  function ops.set(name, value)
    E[name] = value
    return "ok"
  end

  function ops.get(name)
    return "ok", E[name]
  end

  -- Tasks (@std.async) left by an earlier call run when the box waits. `pump` runs the ones that are ready
  -- and, with a timeout, waits for the others, up to the timeout or until none is alive; -> how many are.
  function ops.pump(timeout)
    local async = real_loaded["@std.async"]
    if not async then return "ok", 0 end
    local deadline = async.now() + timeout
    while true do
      async.sleep(0)
      local alive = #async.tasks()
      local left = deadline - async.now()
      if alive == 0 or left <= 0 then return "ok", alive end
      async.sleep(left < 0.02 and left or 0.02)
    end
  end

  -- Runs the box's tasks until the descriptor can be read: true, or nil, message, code.
  function ops.wait_readable(fd, timeout)
    return "ok", real_require("@std.async").readable(fd, timeout)
  end

  local function dispatch(op, ...)
    return ops[op](...)
  end

  return dispatch, handler
end

return boot

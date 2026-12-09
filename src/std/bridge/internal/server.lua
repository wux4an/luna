-- The side of one bridge client that runs in its box (internals/specs/luna-bridge.md): reads the engine's
-- messages from the client's pipe, runs each call as a task, writes the answers, and calls the engine's
-- functions when luna-side code asks. The host (host.lua) starts it with `box:run` in a thread of its own.
local async = require("@std.async")
local wire = require("@std.bridge.internal.wire")
local fs = require("@std.fs")
local int64 = require("@std.int64")

local unpack = unpack

---@class std.bridge.internal.server
local server = {}

-- The current client of this box: set by `run`, read by @std.bridge.
server.current = nil

local function log(state, text)
  if not state.log then return end
  local file = fs.open(state.dir .. "/log", "a")
  if file then
    file:write(("[%s] %s\n"):format(state.id, text))
    file:close()
  end
  if state.dev then io.stderr:write(("luna bridge: [%s] %s\n"):format(state.id, text)) end
end

-- Values ----------------------------------------------------------------------------------------------

local function add_handle(state, value)
  state.next_handle = state.next_handle + 1
  state.handles[state.next_handle] = value
  return { __luna = "handle", id = state.next_handle }
end

-- A table with no metatable is data, and so is one whose metatable only marks it (json's arrays): a metatable
-- with behaviour (an object's methods) makes the table a handle.
local BEHAVIOUR = { "__index", "__newindex", "__call", "__len", "__metatable", "__gc", "__eq", "__pairs" }
local function is_data(value)
  local meta = getmetatable(value)
  if meta == nil then return true end
  if type(meta) ~= "table" then return false end
  for _, name in ipairs(BEHAVIOUR) do
    if rawget(meta, name) ~= nil then return false end
  end
  return true
end

local function export(state, value, active)
  local kind = type(value)
  if kind == "nil" or kind == "boolean" or kind == "number" or kind == "string" then return value end
  if kind == "table" then
    if not is_data(value) or active[value] then return add_handle(state, value) end
    active[value] = true
    local out = {}
    for k, v in pairs(value) do
      local key_kind = type(k)
      if key_kind ~= "string" and key_kind ~= "number" and key_kind ~= "boolean" then
        error("a table with a key of type " .. key_kind .. " cannot cross to the engine", 0)
      end
      out[k] = export(state, v, active)
    end
    active[value] = nil
    -- (data with a `__luna` key of its own is wrapped, so it is never taken for a control value)
    if rawget(value, "__luna") ~= nil then return { __luna = "table", value = out } end
    return out
  end
  if kind == "userdata" and int64.is(value) then return { __luna = "int64", value = tostring(value) } end
  return add_handle(state, value)
end

local function pack(...) return { n = select("#", ...), ... } end

local function export_list(state, n, ...)
  local list = { n = n }
  local args = { ... }
  for i = 1, n do list[i] = export(state, args[i], {}) end
  return list
end

local call_engine

local import

-- Does `value` have exactly the keys `...`?
local function only(value, ...)
  local want = { ... }
  local count = 0
  for key in pairs(value) do
    count = count + 1
    local found = false
    for _, name in ipairs(want) do
      if key == name then found = true end
    end
    if not found then return false end
  end
  return count == #want
end

local function import_copy(state, value)
  local out = {}
  for k, v in pairs(value) do out[k] = import(state, v) end
  return out
end

import = function(state, value)
  if type(value) ~= "table" then return value end
  local tag = value.__luna
  if tag == nil then return import_copy(state, value) end
  if tag == "handle" and only(value, "__luna", "id") then
    local object = state.handles[value.id]
    if object == nil then error("unknown or released handle #" .. tostring(value.id), 0) end
    return object
  elseif tag == "callback" and only(value, "__luna", "id") then
    local id = value.id
    return function(...) return call_engine(state, { fn = id }, ...) end
  elseif tag == "int64" and only(value, "__luna", "value") then
    if type(value.value) ~= "string" then error("a bad int64", 0) end
    return int64(value.value)
  elseif tag == "table" and only(value, "__luna", "value") and type(value.value) == "table" then
    return import_copy(state, value.value)
  end
  error("a value that is not understood", 0)
end

local function import_args(state, list)
  local n = type(list) == "table" and tonumber(list.n) or 0
  if n < 0 or n > 1000 then error("bad call: too many arguments", 0) end
  local out = {}
  for i = 1, n do out[i] = import(state, list[i]) end
  return out, n
end

-- Calls into the engine ----------------------------------------------------------------------------------

local function send(state, message)
  local frame, err = wire.frame(message)
  if not frame then error("cannot encode: " .. tostring(err), 0) end
  state.mutex:lock()
  local ok, failure = pcall(function()
    state.sent = state.sent + 1
    assert(fs.write(state.ready, ("%012d"):format(state.sent)))
    local rest = frame
    while #rest > 0 do
      if state.closed then error("the box is closed", 0) end
      local n = assert(state.res:write(rest))
      if n == 0 then
        assert(async.writable(state.res:fd()))
      else
        rest = rest:sub(n + 1)
      end
    end
  end)
  state.mutex:unlock()
  if not ok then error(failure, 0) end
end

call_engine = function(state, target, ...)
  state.next_out = state.next_out + 1
  local id = state.next_out
  local event = async.event()
  state.pending[id] = { event = event }
  local n = select("#", ...)
  send(state, { kind = "callback", id = id, name = target.name, fn = target.fn, args = export_list(state, n, ...) })
  event:wait()
  local answer = state.pending[id].answer
  state.pending[id] = nil
  if answer.kind == "error" then error(tostring(answer.message), 0) end
  local list = answer.values or {}
  local count = answer.n or #list
  local out = {}
  for i = 1, count do out[i] = import(state, list[i]) end
  return unpack(out, 1, count)
end

-- Calls from the engine -----------------------------------------------------------------------------------

local function check_names(path)
  if type(path) ~= "table" or #path == 0 then error("bad call: no name", 0) end
  for _, name in ipairs(path) do
    if type(name) ~= "string" or not name:match("^[%a_][%w_]*$") or name == "internal" or name == "native" then
      error("bad name in a call: " .. tostring(name), 0)
    end
  end
end

-- Does the error say that the module `name` itself is not there (and not a module it loads)?
local function absent(err, name) return tostring(err):find("module '" .. name .. "' not found", 1, true) ~= nil end

-- The function at `names` below the module loaded by `load(prefix .. name)`: tries the longest module name first.
-- A module that is there and fails to load reports its own error.
local function resolve(names, load, prefix)
  local failure
  for i = #names - 1, 1, -1 do
    local name = prefix .. table.concat(names, ".", 1, i)
    local ok, module = pcall(load, name)
    if not ok then
      if not absent(module, name) then failure = failure or tostring(module) end
    elseif type(module) == "table" or type(module) == "function" then
      local value = module
      for j = i + 1, #names do
        if type(value) ~= "table" then
          value = nil
          break
        end
        value = value[names[j]]
      end
      if value ~= nil then return value end
    end
  end
  if failure then error(failure, 0) end
  if prefix == "@std." then
    local top = prefix .. names[1]
    local ok, err = pcall(load, top)
    if not ok and absent(err, top) then
      error(
        top ..
        " is not in this host: a bundle holds only the @std modules its scripts use (add it to [bridge] std in Luna.toml)",
        0)
    end
  end
  error("luna has no function " .. table.concat(names, "."), 0)
end

local function callable(value, names)
  if type(value) == "function" then return value end
  local meta = type(value) == "table" and getmetatable(value)
  if type(meta) == "table" and rawget(meta, "__call") then return value end
  error(table.concat(names, ".") .. " is a " .. type(value) .. ", not a function", 0)
end

local function split(name)
  local parts = {}
  for part in tostring(name):gmatch("[^.]+") do parts[#parts + 1] = part end
  return parts
end

local function execute(state, message)
  local args, n = import_args(state, message.args)
  local op = message.op
  if op == "std" then
    check_names(message.path)
    local fn = callable(resolve(message.path, require, "@std."), message.path)
    return fn(unpack(args, 1, n))
  elseif op == "module" then
    local names = split(message.name)
    check_names(names)
    local fn = callable(resolve(names, require, ""), names)
    return fn(unpack(args, 1, n))
  elseif op == "method" then
    local object = state.handles[message.handle]
    if object == nil then error("unknown or released handle #" .. tostring(message.handle), 0) end
    if message.name == nil then return object(unpack(args, 1, n)) end
    local name = tostring(message.name)
    if name:sub(1, 2) == "__" then error("cannot call " .. name, 0) end
    local method = object[name]
    if type(method) ~= "function" then error("the handle has no method " .. name, 0) end
    return method(object, unpack(args, 1, n))
  elseif op == "close" then
    local object = state.handles[message.handle]
    state.handles[message.handle] = nil
    if object ~= nil and (type(object) == "table" or type(object) == "userdata") then
      local ok, method = pcall(function() return object.close end)
      if ok and type(method) == "function" then return method(object, unpack(args, 1, n)) end
    end
    return true
  elseif op == "run" then
    if type(message.code) ~= "string" then error("run: code expected", 0) end
    local chunk, err = state.loadstring(message.code, "=luna.run")
    if not chunk then error(err, 0) end
    return chunk(unpack(args, 1, n))
  end
  error("unknown call " .. tostring(op), 0)
end

local function run_call(state, message)
  if state.before then state.before() end
  local what = message.op == "std" and table.concat(type(message.path) == "table" and message.path or {}, ".")
    or tostring(message.name or message.op)
  if state.dev then log(state, "call " .. what) end
  local out = pack(pcall(execute, state, message))
  local reply
  if out[1] then
    local ok, values = pcall(export_list, state, out.n - 1, unpack(out, 2, out.n))
    if ok then
      reply = { kind = "result", id = message.id, values = values, n = out.n - 1 }
    else
      reply = { kind = "error", id = message.id, message = tostring(values) }
    end
  else
    reply = { kind = "error", id = message.id, message = tostring(out[2]) }
  end
  local ok, err = pcall(send, state, reply)
  if not ok and tostring(err):find("^cannot encode") then
    -- a reply that cannot be encoded (too large, too deep): the engine gets a short error, never silence
    ok, err = pcall(send, state,
      { kind = "error", id = message.id, message = "the reply cannot be sent: " .. tostring(err) })
  end
  if not ok then log(state, "cannot answer: " .. tostring(err)) end
end

-- The loop ----------------------------------------------------------------------------------------------

-- What is wrong with a message, or nil: the engine is not trusted to send the shapes the loop reads.
local function shape(message)
  if type(message) ~= "table" then return "not a table" end
  local kind = message.kind
  if kind == "bye" then return nil end
  if kind == "call" then
    if type(message.id) ~= "number" or type(message.op) ~= "string" then return "a call without an id and an op" end
    if message.args ~= nil and type(message.args) ~= "table" then return "a call with bad arguments" end
  elseif kind == "result" or kind == "error" then
    if type(message.id) ~= "number" then return "an answer without an id" end
  elseif kind == "release" then
    if type(message.handle) ~= "number" then return "a release without a handle" end
  else
    return "an unknown kind"
  end
  return nil
end

---Serves one client until it says goodbye or the stream breaks.
---@param opts table `dir`, `id`, `engine` (the engine's Lua), `log`, `dev`, `before`
---@return string reason `"bye"`, or why it ended
function server.run(opts)
  local state = {
    dir = opts.dir,
    id = opts.id,
    engine = opts.engine,
    log = opts.log,
    dev = opts.dev,
    handles = {},
    next_handle = 0,
    pending = {},
    next_out = 0,
    sent = 0,
    mutex = async.mutex(),
    loadstring = opts.loadstring,
    ready = opts.dir .. "/c" .. opts.id .. ".ready",
  }
  local err
  state.req, err = fs.fifo(opts.dir .. "/c" .. opts.id .. ".req")
  if not state.req then return "cannot open the request pipe: " .. tostring(err) end
  state.res, err = fs.fifo(opts.dir .. "/c" .. opts.id .. ".res")
  if not state.res then return "cannot open the answer pipe: " .. tostring(err) end
  if opts.dev then
    -- --dev: the host writes a number to `gen` whenever a luna-side module changes; the modules this box
    -- loaded since it started (everything but @std) are forgotten, so the next call reads them again.
    local baseline = {}
    for name in pairs(package.loaded) do baseline[name] = true end
    local seen = fs.read(opts.dir .. "/gen")
    state.before = function()
      local now = fs.read(opts.dir .. "/gen")
      -- (nil: the host is rewriting the file right now, which Windows can refuse a reader; the next call looks again)
      if now == nil or now == seen then return end
      seen = now
      local dropped = 0
      for name in pairs(package.loaded) do
        if not baseline[name] and not name:find("^@?std%.") then
          package.loaded[name] = nil
          dropped = dropped + 1
        end
      end
      log(state, ("reloaded %d module(s)"):format(dropped))
    end
  end
  assert(fs.write(opts.dir .. "/c" .. opts.id .. ".open", "", { mode = "600" }))
  server.current = { id = opts.id, engine = opts.engine, call = function(...) return call_engine(state, ...) end }
  local reader = wire.reader()
  -- The welcome goes out in a task of its own: on Windows a server pipe takes no write until its client has
  -- connected, and a client that never opens its answer pipe must not keep the box from reading (and judging) it.
  local welcome_failure
  async.spawn(function()
    local sent, failure = pcall(send, state, { kind = "welcome", client = opts.id })
    if not sent then welcome_failure = tostring(failure) end
  end)
  local reason = "bye"
  while true do
    if welcome_failure then
      reason = welcome_failure
      break
    end
    local ready, message = reader:next()
    if ready == nil then
      reason = "bad message: " .. tostring(message)
      break
    elseif ready then
      local problem = shape(message)
      if problem then
        reason = "bad message: " .. problem
        break
      end
      local kind = message.kind
      if kind == "bye" then break end
      if kind == "call" then
        async.spawn(run_call, state, message)
      elseif kind == "result" or kind == "error" then
        local entry = state.pending[message.id]
        if entry then
          entry.answer = message
          entry.event:set()
        end
      elseif kind == "release" then
        state.handles[message.handle] = nil
      end
    else
      assert(async.readable(state.req:fd()))
      local chunk, read_err = state.req:read(65536)
      if not chunk then
        reason = "read failed: " .. tostring(read_err)
        break
      end
      -- Windows: nothing came and the client's end has broken (it died: a pipe has no other way to say so, see
      -- internals/specs/luna-bridge.md); what it wrote before is read first, so a goodbye is never lost.
      if chunk == "" and state.req.gone and state.req:gone() then
        reason = "the client is gone"
        break
      end
      reader:push(chunk)
    end
  end
  state.closed = true
  state.req:close()
  state.res:close()
  server.current = nil
  return reason
end

return server

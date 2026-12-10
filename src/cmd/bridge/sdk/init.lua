-- luna's SDK for engines that embed Lua (internals/specs/luna-bridge.md): `local luna = require("luna")`.
-- One file, core Lua only (io, os, string, table, math): Lua 5.1 to 5.4 and LuaJIT, no C module, no `load` of
-- data. It talks to a luna host (`luna bridge serve`) through named pipes. Its wire reader and writer are
-- kept in step with src/std/bridge/internal/wire.lua (tests/bridge/wire_test.lua checks they agree).
local luna = { version = "0.1" }

local unpack = table.unpack or unpack
local searchers = package.searchers or package.loaders

if not (io and io.open and os and os.getenv and os.time) then
  error("[luna] this Lua has no io and os: the luna SDK needs them (engines without them are not supported)", 2)
end

-- Wire (a copy of src/std/bridge/internal/wire.lua's encode and decode) --------------------------------

local MAX, DEPTH = 16 * 1024 * 1024, 100
local format, byte, sub, find, concat = string.format, string.byte, string.sub, string.find, table.concat

-- Windows: `\` separators, cmd for the shell, named pipes for the FIFOs (src/std/fs/fifo_windows.c).
local WINDOWS = package.config:sub(1, 1) == "\\"

local function escape(c)
  if c == '"' then return '\\"' end
  if c == "\\" then return "\\\\" end
  return format("\\%03d", byte(c))
end

local function key_order(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then return ta < tb end
  if ta == "boolean" then return (not a) and b end
  return a < b
end

local encode_value

local function encode_table(value, out, depth, active)
  if depth > DEPTH then return nil, "table nested too deep" end
  if active[value] then return nil, "table with a cycle" end
  active[value] = true
  local n = #value
  local keyed = {}
  for key in pairs(value) do
    local kind = type(key)
    if kind == "number" then
      if key ~= key then return nil, "NaN key" end
      if not (key >= 1 and key <= n and key == math.floor(key)) then keyed[#keyed + 1] = key end
    elseif kind == "string" or kind == "boolean" then
      keyed[#keyed + 1] = key
    else
      return nil, "key of type " .. kind
    end
  end
  table.sort(keyed, key_order)
  out[#out + 1] = "{"
  local first = true
  for i = 1, n do
    if not first then out[#out + 1] = "," end
    first = false
    local ok, err = encode_value(value[i], out, depth + 1, active)
    if not ok then return nil, err end
  end
  for _, key in ipairs(keyed) do
    if not first then out[#out + 1] = "," end
    first = false
    out[#out + 1] = "["
    local ok, err = encode_value(key, out, depth + 1, active)
    if not ok then return nil, err end
    out[#out + 1] = "]="
    ok, err = encode_value(value[key], out, depth + 1, active)
    if not ok then return nil, err end
  end
  out[#out + 1] = "}"
  active[value] = nil
  return true
end

encode_value = function(value, out, depth, active)
  local kind = type(value)
  if kind == "string" then
    out[#out + 1] = '"' .. value:gsub('[%c"\\\127]', escape) .. '"'
  elseif kind == "number" then
    if value ~= value then
      out[#out + 1] = "nan"
    elseif value == math.huge then
      out[#out + 1] = "inf"
    elseif value == -math.huge then
      out[#out + 1] = "-inf"
    else
      out[#out + 1] = format("%.17g", value)
    end
  elseif kind == "boolean" then
    out[#out + 1] = value and "true" or "false"
  elseif kind == "nil" then
    out[#out + 1] = "nil"
  elseif kind == "table" then
    return encode_table(value, out, depth, active)
  else
    return nil, "a " .. kind .. " cannot cross"
  end
  return true
end

local function encode(value)
  local out = {}
  local ok, err = encode_value(value, out, 1, {})
  if not ok then return nil, err end
  local text = concat(out)
  if #text > MAX then return nil, "message too large" end
  return text
end

local decode_value

local function problem(pos, message) return nil, format("%s at byte %d", message, pos) end

local function decode_string(text, pos)
  local out, start = {}, pos + 1
  while true do
    local stop = find(text, '[%c"\\\127]', start)
    if not stop then return problem(pos, "unterminated string") end
    local c = sub(text, stop, stop)
    out[#out + 1] = sub(text, start, stop - 1)
    if c == '"' then return concat(out), stop + 1 end
    if c ~= "\\" then return problem(stop, "control byte in a string") end
    local nxt = sub(text, stop + 1, stop + 1)
    if nxt == '"' or nxt == "\\" then
      out[#out + 1] = nxt
      start = stop + 2
    else
      local digits = sub(text, stop + 1, stop + 3)
      local code = find(digits, "^%d%d%d$") and tonumber(digits)
      if not code or code > 255 then return problem(stop, "bad escape") end
      out[#out + 1] = string.char(code)
      start = stop + 4
    end
  end
end

local function decode_number(text, pos)
  local _, stop = find(text, "^%-?%d+", pos)
  if not stop then return problem(pos, "unexpected byte") end
  local _, frac = find(text, "^%.%d+", stop + 1)
  stop = frac or stop
  local _, exp = find(text, "^[eE][%+%-]?%d+", stop + 1)
  stop = exp or stop
  if stop - pos > 40 then return problem(pos, "number too long") end
  local number = tonumber(sub(text, pos, stop))
  if not number then return problem(pos, "bad number") end
  return number, stop + 1
end

local WORDS = { ["nil"] = true, ["true"] = true, ["false"] = true, ["nan"] = true, ["inf"] = true, ["-inf"] = true }

local function decode_table(text, pos, depth)
  if depth > DEPTH then return problem(pos, "table nested too deep") end
  local result, index = {}, 0
  pos = pos + 1
  if sub(text, pos, pos) == "}" then return result, pos + 1 end
  while true do
    if sub(text, pos, pos) == "[" then
      local key, after, err = decode_value(text, pos + 1, depth + 1)
      if after == nil then return nil, err end
      local kind = type(key)
      if kind ~= "string" and kind ~= "number" and kind ~= "boolean" or key ~= key then return problem(pos, "bad key") end
      if sub(text, after, after + 1) ~= "]=" then return problem(after, "expected ]=") end
      if result[key] ~= nil then return problem(pos, "duplicate key") end
      local value, after_value, err2 = decode_value(text, after + 2, depth + 1)
      if after_value == nil then return nil, err2 end
      result[key], pos = value, after_value
    else
      local value, after, err = decode_value(text, pos, depth + 1)
      if after == nil then return nil, err end
      index = index + 1
      if result[index] ~= nil then return problem(pos, "duplicate key") end
      result[index], pos = value, after
    end
    local c = sub(text, pos, pos)
    if c == "}" then return result, pos + 1 end
    if c ~= "," then return problem(pos, "expected , or }") end
    pos = pos + 1
  end
end

decode_value = function(text, pos, depth)
  local c = sub(text, pos, pos)
  if c == '"' then
    local value, after = decode_string(text, pos)
    if value == nil then return nil, nil, after end
    return value, after
  elseif c == "{" then
    local value, after = decode_table(text, pos, depth)
    if value == nil then return nil, nil, after end
    return value, after
  elseif c == "-" and sub(text, pos, pos + 3) == "-inf" then
    return -math.huge, pos + 4
  elseif c:find("^[%d%-]") then
    local value, after = decode_number(text, pos)
    if value == nil then return nil, nil, after end
    return value, after
  end
  for word in pairs(WORDS) do
    if sub(text, pos, pos + #word - 1) == word then
      local value
      if word == "true" then
        value = true
      elseif word == "false" then
        value = false
      elseif word == "nan" then
        value = 0 / 0
      elseif word == "inf" then
        value = math.huge
      end
      return value, pos + #word
    end
  end
  return nil, nil, format("unexpected byte at %d", pos)
end

local function decode(text)
  if type(text) ~= "string" then return nil, "a string expected" end
  if #text > MAX then return nil, "message too large" end
  local value, after, message = decode_value(text, 1, 1)
  if after == nil then return nil, tostring(message) end
  if after ~= #text + 1 then return nil, format("trailing bytes at %d", after) end
  return value
end

-- Where the host is -------------------------------------------------------------------------------------

local settings = { server = "auto", luna = nil, timeout = 10, root = nil, dir = nil, bin = nil, sleep = nil }
local ROOT = nil -- `luna bridge init` writes the project's directory here

--- Configures the SDK; call it before the first call.
---@param options table `server` ("auto" or "attach"), `luna` (the path of luna), `timeout` (seconds), `root` (the project), `dir` (the host's directory), `sleep` (a function that waits that many seconds without using the CPU: the engine's own, such as `love.timer.sleep`)
function luna.config(options)
  for key, value in pairs(options or {}) do
    if settings[key] == nil and key ~= "luna" and key ~= "root" and key ~= "dir" and key ~= "bin" and key ~= "sleep" then
      error("[luna] config: unknown option " .. tostring(key), 2)
    end
    settings[key] = value
  end
  if settings.server ~= "auto" and settings.server ~= "attach" then
    error('[luna] config: server must be "auto" or "attach"', 2)
  end
  if settings.sleep ~= nil and type(settings.sleep) ~= "function" then
    error("[luna] config: sleep must be a function of seconds", 2)
  end
end

-- Two 32-bit polynomial hashes of the root, in doubles (exact below 2^53): the host computes the same.
local function hash(text)
  local a, b = 5381, 52711
  for i = 1, #text do
    local c = byte(text, i)
    a = (a * 33 + c) % 4294967296
    b = (b * 31 + c + 7) % 4294967296
  end
  return format("%08x%08x", a, b)
end

-- luna's cache (src/cmd/build/runtime.lua's cache_dir, and host.lua's copy): on Windows %LOCALAPPDATA%/luna/cache.
local function cache_dir()
  local cache = os.getenv("LUNA_CACHE_DIR")
  if cache and cache ~= "" then return cache end
  local base = os.getenv("XDG_CACHE_HOME")
  if base and base ~= "" then return base .. "/luna" end
  local home, local_app = os.getenv("HOME"), os.getenv("LOCALAPPDATA")
  if home and home ~= "" and not (local_app and local_app ~= "") then return home .. "/.cache/luna" end
  if local_app and local_app ~= "" then return (local_app:gsub("\\", "/")) .. "/luna/cache" end
  return (home or "") .. "/.cache/luna"
end

local function runtime_dir()
  local xdg = os.getenv("XDG_RUNTIME_DIR")
  if xdg and xdg ~= "" then return xdg end
  return cache_dir() .. "/run"
end

-- The root as the host keys it (host.root_key): `/` for `\`, a lower-case drive letter.
local function root_key(root)
  local key = root:gsub("\\", "/")
  return (key:gsub("^(%a):", function(drive) return drive:lower() .. ":" end))
end

local function read_file(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end

-- Linux has /proc. Elsewhere the start time comes from `ps` (macOS: the host's native text is the same) and a
-- Windows process is named by tasklist; the host writes the same identities (host.starttime).
local PROC = read_file("/proc/self/stat") ~= nil

-- The first line a shell command prints (nil when it prints none).
local function shell_line(command)
  if not io.popen then return nil end
  local f = io.popen(command .. (WINDOWS and " 2>NUL" or " 2>/dev/null"))
  local text = f and f:read("*l")
  if f then f:close() end
  text = text and text:match("^%s*(.-)%s*$")
  if text == "" then return nil end
  return text
end

-- The start time of a process, which tells a process from another that reuses its pid.
local function starttime(pid)
  if PROC then
    local stat = read_file("/proc/" .. pid .. "/stat")
    local rest = stat and stat:match("^.*%)%s+(.*)$")
    if not rest then return nil end
    local index = 0
    for word in rest:gmatch("%S+") do
      index = index + 1
      if index == 20 then return word end
    end
    return nil
  end
  if WINDOWS then return nil end
  return shell_line("ps -o lstart= -p " .. pid)
end

-- Whether a process of this pid runs (Windows: tasklist names it).
local function pid_running(pid)
  local f = io.popen('tasklist /FI "PID eq ' .. pid .. '" /NH 2>NUL')
  local text = f and f:read("*a") or ""
  if f then f:close() end
  return (" " .. text .. " "):find("%s" .. pid .. "%s") ~= nil
end

local function alive(dir)
  local text = read_file(dir .. "/pid")
  local pid, start
  if text then pid, start = text:match("^(%d+) (.+)$") end
  if not pid then return false end
  if WINDOWS then return pid_running(pid) end
  return starttime(pid) == start
end

-- The pid and start time of this process, as the host records a client's ("0" where Lua cannot tell them).
local function self_identity()
  if PROC then
    local stat = read_file("/proc/self/stat")
    local pid = stat and stat:match("^(%d+)")
    return pid or "0", pid and starttime(pid) or "0"
  end
  if WINDOWS then return "0", "0" end
  -- (the shell that io.popen starts has this process as its parent)
  local pid = shell_line("echo $PPID")
  if not pid or not pid:match("^%d+$") then return "0", "0" end
  return pid, starttime(pid) or "0"
end

-- An absolute path: `/...`, or `C:/...` on Windows (paths here use `/`).
local function is_absolute(path)
  return sub(path, 1, 1) == "/" or path:match("^%a:/") ~= nil
end

-- Removes `.` and `..` from an absolute path (its drive letter stays).
local function normalize(path)
  local drive, rest = path:match("^(%a:)(/.*)$")
  if not drive then
    drive, rest = "", path
  end
  local parts = {}
  for part in rest:gmatch("[^/]+") do
    if part == ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return drive .. "/" .. concat(parts, "/")
end

local function working_directory()
  local text = shell_line(WINDOWS and "cd" or "pwd -P")
  if text and WINDOWS then
    text = text:gsub("\\", "/")
    if text:match("^%a:/") then return text end
  elseif text and sub(text, 1, 1) == "/" then
    return text
  end
  local pwd = os.getenv("PWD")
  if pwd and sub(pwd, 1, 1) == "/" then return pwd end
  return nil
end

local found_root, found_root_done

-- The project this file is in: `<root>/luna/init.lua`, else the current directory when it holds `luna/init.lua`.
local function script_root()
  if found_root_done then return found_root end
  found_root_done = true
  local info = debug and debug.getinfo and debug.getinfo(1, "S")
  local source = info and info.source
  local dir
  if type(source) == "string" and source:sub(1, 1) == "@" then
    local path = (source:sub(2):gsub("\\", "/"))
    dir = path:match("^(.*)/luna/init%.lua$") or (path == "luna/init.lua" and ".") or nil
  end
  if not dir and read_file("luna/init.lua") then dir = "." end
  if not dir then return nil end
  if not is_absolute(dir) then
    local base = working_directory()
    if not base then return nil end
    dir = base .. "/" .. dir
  end
  found_root = normalize(dir)
  return found_root
end

-- The roots to look for a host under: what the program set, where this file is, what `luna bridge init` wrote.
local function roots()
  local list = {}
  local function add(root)
    if root and root ~= "" then list[#list + 1] = root end
  end
  add(settings.root)
  add(os.getenv("LUNA_BRIDGE_ROOT"))
  add(script_root())
  add(ROOT)
  return list
end

local function dir_of(root) return runtime_dir() .. "/luna-bridge-" .. hash(root_key(root)) end

---@return string
local function host_dir()
  if settings.dir then return settings.dir end
  local list = roots()
  if #list == 0 then
    error("[luna] the project's directory is unknown: call luna.config{root = ...} before the first call", 3)
  end
  for _, root in ipairs(list) do
    if alive(dir_of(root)) then return dir_of(root) end
  end
  return dir_of(list[1])
end

luna._hash, luna._encode, luna._decode, luna._host_dir, luna._baked = hash, encode, decode, host_dir, ROOT

---@return string
local function random_hex(n)
  local f = io.open("/dev/urandom", "rb")
  local out = {}
  if f then
    local bytes = f:read(n)
    f:close()
    if bytes and #bytes == n then
      for i = 1, n do out[i] = format("%02x", byte(bytes, i)) end
      return concat(out)
    end
  end
  math.randomseed(os.time() + math.floor((os.clock() * 1000000) % 1000000))
  for i = 1, n do out[i] = format("%02x", math.random(0, 255)) end
  return concat(out)
end

local function shell_quote(text)
  if WINDOWS then return '"' .. (text:gsub('"', "")) .. '"' end
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function command_to_start()
  local root = roots()[1]
  local exe = settings.luna or os.getenv("LUNA") or "luna"
  local program = shell_quote(exe) .. " bridge serve --detach"
  local bundled = {}
  if settings.bin then
    bundled[1] = settings.bin
  elseif root then
    for _, name in ipairs({ "linux-amd64", "linux-arm64", "linux-rv64", "macos-arm64", "macos-amd64",
      "windows-amd64.exe" }) do
      local path = root .. "/luna/bin/luna-" .. name
      local f = io.open(path, "rb")
      if f then
        f:close()
        bundled[#bundled + 1] = path
      end
    end
  end
  if not settings.luna and #bundled > 0 then program = shell_quote(bundled[1]) .. " serve --detach" end
  if root then program = "cd " .. shell_quote(root) .. " && " .. program end
  return program
end

-- Connection -----------------------------------------------------------------------------------------------

---@type {req: file*, res: file*, ready: string, consumed: integer, dir: string, id: string}?
local conn
local answers, callbacks, exposed = {}, {}, {}
local next_id, next_callback = 0, 0

-- Waits `seconds`. The engine's own sleep (`luna.config{sleep = ...}`) is used on every system. Without one, POSIX has
-- `sleep`; Windows has no way to wait from core Lua (cmd's sleeps are whole seconds, and a process per tick would
-- flash a console window in a GUI engine), so the clock is read until the time is gone: it costs a core while it waits,
-- which is why an engine on Windows should give a `sleep`.
local function pause(seconds)
  if settings.sleep then
    settings.sleep(seconds)
  elseif WINDOWS then
    local stop = os.clock() + seconds
    while os.clock() < stop do end
  elseif os.execute then
    os.execute("sleep " .. format("%.2f", seconds) .. " 2>/dev/null")
  end
end

-- Polls `predicate` with a pause that grows to 0.2 s, for `timeout` seconds.
local function wait_for(predicate, what)
  local timeout = settings.timeout or 10
  local started, waited, step = os.time(), 0, 0.02
  while true do
    local value = predicate()
    if value then return value end
    if waited >= timeout or os.time() - started > timeout + 1 then error("[luna] " .. what, 0) end
    pause(step)
    if os.execute or settings.sleep then waited = waited + step end
    step = math.min(step * 2, 0.2)
  end
end

local function drop()
  if conn then
    pcall(function() conn.req:close() end)
    pcall(function() conn.res:close() end)
  end
  conn = nil
  answers = {}
end

local function write_payload(payload)
  if not conn then error("[luna] not connected", 0) end
  -- (the pipe is open for reading here too, so a write never meets a closed pipe: the host is looked at first)
  if not alive(conn.dir) then
    drop()
    error("[luna] the host is gone", 0)
  end
  local f = conn.req
  local ok = f:write(#payload, "\n", payload)
  if ok then ok = f:flush() end
  if not ok then
    drop()
    error("[luna] the host is gone", 0)
  end
end

local function write_message(message)
  local payload, err = encode(message)
  if not payload then error("[luna] " .. err, 0) end
  write_payload(payload)
end

local function read_message()
  if not conn then error("[luna] not connected", 0) end
  local f = conn.res
  local head = f:read("*l")
  if not head then
    drop()
    error("[luna] the host is gone", 0)
  end
  local length = head:match("^(%d+)$")
  length = length and tonumber(length)
  if not length or length > MAX then
    drop()
    error("[luna] the host sent something that is not a bridge message", 0)
  end
  local payload = ""
  if length > 0 then payload = f:read(length) end
  if not payload or #payload ~= length then
    drop()
    error("[luna] the host is gone", 0)
  end
  conn.consumed = conn.consumed + 1
  local message, err = decode(payload)
  if type(message) ~= "table" then error("[luna] the host sent a bad message: " .. tostring(err), 0) end
  return message
end

-- The FIFO at a path of the host's directory: the file itself, or on Windows the named pipe the host made for it
-- (\\.\pipe\luna-bridge-<hash of the directory>-<name>, as src/std/fs/fifo_windows.c names it).
local function fifo_path(path)
  if not WINDOWS then return path end
  local dir, name = path:match("^(.*)/([^/]*)$")
  return "\\\\.\\pipe\\luna-bridge-" .. hash(dir or "") .. "-" .. (name or path)
end

local function connect()
  if conn then return conn end
  local dir = host_dir()
  if not alive(dir) then
    if settings.server == "attach" then
      error("[luna] no luna host is running for this project (start it with `luna bridge serve`)", 0)
    end
    os.execute(command_to_start() .. (WINDOWS and " >NUL 2>&1" or " >/dev/null 2>&1"))
    dir = host_dir()
  end
  local token = wait_for(function() return alive(dir) and read_file(dir .. "/token") end,
    "the luna host did not start (is luna installed? try luna.config{luna = \"/path/to/luna\"})")
  token = token:gsub("%s+", "")
  local id = random_hex(8)
  -- (opened for reading and writing: never blocks, and never makes a file where the pipe is not)
  local hello = io.open(fifo_path(dir .. "/connect"), "r+b")
  if not hello then error("[luna] cannot reach the luna host (" .. dir .. ")", 0) end
  local version = (_VERSION or "Lua"):gsub("%s", "_")
  local jit = rawget(_G, "jit")
  if type(jit) == "table" and jit.version then version = jit.version:gsub("%s", "_") end
  local pid, start = self_identity()
  hello:write(token, " ", id, " ", version, " ", pid, " ", start, "\n")
  hello:flush()
  hello:close()
  -- the host makes this file once it holds both pipes: opening the answers before that could wait for ever
  wait_for(function()
    if not alive(dir) then error("[luna] the host is gone", 0) end
    local f = io.open(dir .. "/c" .. id .. ".open", "rb")
    if f then f:close() end
    return f
  end, "the luna host did not answer (a wrong token, or a host that is not for this project)")
  local res = io.open(fifo_path(dir .. "/c" .. id .. ".res"), "rb")
  local req = io.open(fifo_path(dir .. "/c" .. id .. ".req"), "r+b")
  if not res or not req then error("[luna] the luna host did not answer", 0) end
  req:setvbuf("full")
  conn = { req = req, res = res, ready = dir .. "/c" .. id .. ".ready", consumed = 0, dir = dir, id = id }
  local welcome = read_message()
  if welcome.kind ~= "welcome" then
    drop()
    error("[luna] the luna host refused the connection: " .. tostring(welcome.message), 0)
  end
  return conn
end

-- Values --------------------------------------------------------------------------------------------------
-- Control values travel as tables with a `__luna` tag: {__luna = "handle", id}, {__luna = "callback", id},
-- {__luna = "int64", value}. A data table that has a `__luna` key of its own is wrapped as
-- {__luna = "table", value = data}, so data is never taken for a control value.

local PROXY = {} -- metatable of handles
local NODE = {} -- metatable of luna.std paths
local METHOD = {} -- metatable of a handle's method
local INT64 = {} -- metatable of an int64 from luna

local function path_of(node) return rawget(node, "__path") end

--- An int64 for luna: `luna.int64("9007199254740993")`. An int64 that luna sends arrives as one (`value` is its digits).
---@param text string|number
---@return table
function luna.int64(text) return setmetatable({ value = tostring(text) }, INT64) end

INT64.__tostring = function(self) return self.value end

local function check_handle(handle)
  if not conn or conn.id ~= rawget(handle, "__conn") then error("[luna] handle of a closed connection", 0) end
  return rawget(handle, "__handle")
end

local function to_wire(value, active)
  local kind = type(value)
  if kind == "function" then
    next_callback = next_callback + 1
    callbacks[next_callback] = value
    return { __luna = "callback", id = next_callback }
  elseif kind == "table" then
    local meta = getmetatable(value)
    if meta == PROXY then return { __luna = "handle", id = check_handle(value) } end
    if meta == INT64 then return { __luna = "int64", value = value.value } end
    if meta ~= nil then error("[luna] a table with a metatable cannot cross to luna", 0) end
    if active[value] then error("[luna] a table with a cycle cannot cross to luna", 0) end
    active[value] = true
    local out = {}
    for k, v in pairs(value) do
      local key_kind = type(k)
      if key_kind ~= "string" and key_kind ~= "number" and key_kind ~= "boolean" then
        error("[luna] cannot send a table key of type " .. key_kind, 0)
      end
      out[k] = to_wire(v, active)
    end
    active[value] = nil
    if rawget(value, "__luna") ~= nil then return { __luna = "table", value = out } end
    return out
  elseif kind == "userdata" or kind == "thread" then
    error("[luna] a " .. kind .. " cannot cross to luna", 0)
  end
  return value
end

local function pack_args(...)
  local n = select("#", ...)
  local list = { n = n }
  for i = 1, n do list[i] = to_wire((select(i, ...)), {}) end
  return list
end

local function release(handle)
  local id = rawget(handle, "__handle")
  if conn and id and conn.id == rawget(handle, "__conn") then pcall(write_message, { kind = "release", handle = id }) end
end

local function make_proxy(id) return setmetatable({ __handle = id, __conn = conn and conn.id }, PROXY) end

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

local from_wire

local function copy_from_wire(value)
  local out = {}
  for k, v in pairs(value) do out[k] = from_wire(v) end
  return out
end

from_wire = function(value)
  if type(value) ~= "table" then return value end
  local tag = value.__luna
  if tag == nil then return copy_from_wire(value) end
  if tag == "handle" and only(value, "__luna", "id") then return make_proxy(value.id) end
  if tag == "int64" and only(value, "__luna", "value") and type(value.value) == "string" then
    return luna.int64(value.value)
  end
  if tag == "table" and only(value, "__luna", "value") and type(value.value) == "table" then
    return copy_from_wire(value.value)
  end
  error("[luna] the host sent a value that is not understood", 0)
end

local function unpack_values(message)
  local values = message.values or {}
  local n = message.n or #values
  local out = {}
  for i = 1, n do out[i] = from_wire(values[i]) end
  return unpack(out, 1, n)
end

-- Serving what luna asks of the engine ---------------------------------------------------------------------

local function pack(...) return { n = select("#", ...), ... } end

local function serve_callback(message)
  local fn
  if message.fn then
    fn = callbacks[message.fn]
  else
    fn = exposed[message.name]
  end
  local reply = { kind = "result", id = message.id }
  if not fn then
    reply.kind = "error"
    reply.message = "the engine has no function " .. tostring(message.name or message.fn)
  else
    local args = {}
    local n = type(message.args) == "table" and tonumber(message.args.n) or 0
    local decoded, failure = pcall(function()
      for i = 1, n do args[i] = from_wire(message.args[i]) end
    end)
    if not decoded then
      reply.kind, reply.message = "error", tostring(failure)
    else
      local packed = pack(pcall(fn, unpack(args, 1, n)))
      if packed[1] then
        local values = { n = packed.n - 1 }
        local ok, err = pcall(function()
          for i = 1, values.n do values[i] = to_wire(packed[i + 1], {}) end
        end)
        if ok then
          reply.values, reply.n = values, values.n
        else
          reply.kind, reply.message = "error", tostring(err)
        end
      else
        reply.kind, reply.message = "error", tostring(packed[2])
      end
    end
  end
  local payload, err = encode(reply)
  if not payload then
    reply = { kind = "error", id = message.id, message = "the reply cannot be sent: " .. tostring(err) }
    payload = assert(encode(reply))
  end
  write_payload(payload)
end

local function dispatch(message)
  if message.kind == "callback" then
    serve_callback(message)
  elseif message.kind == "result" or message.kind == "error" then
    answers[message.id] = message
  end
end

local function finish(message)
  if message.kind == "error" then error("[luna] " .. tostring(message.message), 0) end
  return unpack_values(message)
end

local function await(id)
  while true do
    local answer = answers[id]
    if answer then
      answers[id] = nil
      return finish(answer)
    end
    dispatch(read_message())
  end
end

local function send_call(message)
  connect()
  next_id = next_id + 1
  message.id = next_id
  message.kind = "call"
  write_message(message)
  return next_id
end

--- Reads the answers that are ready, and serves the engine functions luna called. A frame loop calls it.
function luna.update()
  if not conn then return end
  while conn do
    local text = read_file(conn.ready)
    local total = text and tonumber(text:match("^(%d+)"))
    if not total or total <= conn.consumed then return end
    dispatch(read_message())
  end
end

-- The API ------------------------------------------------------------------------------------------------

local function call_node(node, ...)
  local id = send_call({ op = "std", path = path_of(node), args = pack_args(...) })
  return await(id)
end

NODE.__index = function(node, key)
  local path = {}
  for i, name in ipairs(path_of(node)) do path[i] = name end
  path[#path + 1] = tostring(key)
  return setmetatable({ __path = path }, NODE)
end
NODE.__call = function(node, ...) return call_node(node, ...) end
NODE.__tostring = function(node) return "luna.std." .. concat(path_of(node), ".") end

luna.std = setmetatable({ __path = {} }, {
  __index = function(_, key) return setmetatable({ __path = { tostring(key) } }, NODE) end,
})

PROXY.__index = function(handle, key)
  return setmetatable({ __handle = rawget(handle, "__handle"), __conn = rawget(handle, "__conn"), __name = key }, METHOD)
end
PROXY.__call = function(handle, ...)
  local target = check_handle(handle)
  local id = send_call({ op = "method", handle = target, args = pack_args(...) })
  return await(id)
end
PROXY.__gc = function(handle) release(handle) end
PROXY.__tostring = function(handle) return "luna handle #" .. tostring(rawget(handle, "__handle")) end

METHOD.__call = function(method, self, ...)
  local name = rawget(method, "__name")
  local target = check_handle(method)
  if name == "close" then
    local id = send_call({ op = "close", handle = target, args = pack_args(...) })
    return await(id)
  end
  local id = send_call({ op = "method", handle = target, name = name, args = pack_args(...) })
  return await(id)
end

--- Releases a handle: luna drops the value it holds.
---@param handle table
function luna.release(handle)
  if getmetatable(handle) == PROXY then
    release(handle)
    rawset(handle, "__handle", nil)
  end
end

--- Calls a function of the bridge's luna-side modules: `luna.call("scores.top", 10)`.
---@param name string `module.function`
---@return any ...
function luna.call(name, ...)
  local id = send_call({ op = "module", name = name, args = pack_args(...) })
  return await(id)
end

--- Runs a chunk of Lua in this client's box on the luna side; `...` is the chunk's arguments.
---@param code string
---@return any ...
function luna.run(code, ...)
  local id = send_call({ op = "run", code = code, args = pack_args(...) })
  return await(id)
end

local JOB = {}
JOB.__index = JOB

--- Starts a call and returns a job at once. `target` is a name for `luna.call`, a function of `luna.std`
--- or a method of a handle.
---@param target string|table
---@return table job `job:done()` and `job:result()`
function luna.async(target, ...)
  local message
  if type(target) == "string" then
    message = { op = "module", name = target, args = pack_args(...) }
  elseif getmetatable(target) == NODE then
    message = { op = "std", path = path_of(target), args = pack_args(...) }
  elseif getmetatable(target) == METHOD then
    message = { op = "method", handle = check_handle(target), name = rawget(target, "__name"), args = pack_args(...) }
  else
    error("[luna] async: a name, a function of luna.std or a method of a handle expected", 2)
  end
  return setmetatable({ id = send_call(message) }, JOB)
end

--- Whether the job has finished (it reads what has arrived first).
---@return boolean
function JOB:done()
  luna.update()
  return answers[self.id] ~= nil or self.taken == true
end

--- The job's results: it waits for them when they have not come.
---@return any ...
function JOB:result()
  if self.taken then error("[luna] the job's result was taken already", 2) end
  self.taken = true
  return await(self.id)
end

--- Offers an engine function to luna-side code (`bridge.engine.<name>(...)`).
---@param name string
---@param fn function
function luna.expose(name, fn)
  if type(name) ~= "string" or type(fn) ~= "function" then error("[luna] expose: a name and a function expected", 2) end
  exposed[name] = fn
end

--- Adds a searcher so that `require("@std.json")` answers with luna's module.
function luna.setup()
  if luna._searcher then return end
  luna._searcher = function(name)
    local module = name:match("^@std%.(.+)$")
    if not module then return nil end
    local node = luna.std
    for part in module:gmatch("[^.]+") do node = node[part] end
    return function() return node end
  end
  table.insert(searchers, 2, luna._searcher)
end

local used = {}

-- A package's directory under `.luna/deps/` (luna's mirror): one path component, every character that is not a
-- letter, digit, `.`, `_`, `~` or `-` written `%XX` (the same rule as luna's `luna.cmd.deps.names.dir`).
local function package_dir(name)
  return (name:gsub("[^%w._~%-]", function(c) return format("%%%02X", byte(c)) end))
end

--- Loads the engine side of a bridge package (`luna bridge add`) and returns what it returns. `spec` is the
--- package's name and a module: `"github.com/ana/love_bridge/love_bridge"`. The file is the module's
--- `engine.lua` in the project's `.luna/deps/` (the package's `src/love_bridge/engine.lua`). It runs once, with
--- the SDK as its `...`; later calls return the same value.
---@param spec string `<host>/<owner>/<repository>/<module>`
---@return any
function luna.use(spec)
  if type(spec) ~= "string" or spec == "" then error("[luna] use: a package and a module expected", 2) end
  local parts = {}
  for part in spec:gmatch("[^/]+") do
    if part == "." or find(part, "..", 1, true) or not part:match("^[%w._~%-]+$") then
      error("[luna] use: " .. spec .. " is not a package name and a module", 2)
    end
    parts[#parts + 1] = part
  end
  if #parts < 4 or sub(spec, 1, 1) == "/" then
    error("[luna] use: write <host>/<owner>/<repository>/<module>, as in luna.use(\"github.com/ana/pkg/mod\")", 2)
  end
  local list = roots()
  if #list == 0 then
    error("[luna] the project's directory is unknown: call luna.config{root = ...} before luna.use", 2)
  end
  local tried
  for count = 3, #parts - 1 do
    local module = concat(parts, "/", count + 1):gsub("%.", "/")
    local dir = package_dir(concat(parts, "/", 1, count))
    for _, root in ipairs(list) do
      local path = root .. "/.luna/deps/" .. dir .. "/" .. module .. "/engine.lua"
      tried = tried or path
      if used[path] ~= nil then return used[path][1] end
      if read_file(path) then
        local chunk, message = loadfile(path)
        if not chunk then error("[luna] use: " .. tostring(message), 2) end
        used[path] = { chunk(luna) }
        return used[path][1]
      end
    end
  end
  error("[luna] use: no engine side for " .. spec .. " (looked for " .. tostring(tried)
    .. "): run `luna bridge add <package>` in the project", 2)
end

--- Says goodbye to the host and closes the connection.
function luna.close()
  if not conn then return end
  pcall(write_message, { kind = "bye" })
  drop()
end

return luna

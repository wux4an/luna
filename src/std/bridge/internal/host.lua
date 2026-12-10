-- The bridge's host (internals/specs/luna-bridge.md): the directory of an app, the token, the connect pipe,
-- and a thread with a box for every client (server.lua). Only @std modules, so that `luna bridge bundle`
-- can build it into a binary.
local async = require("@std.async")
local server = require("@std.bridge.internal.server")
local wire = require("@std.bridge.internal.wire")
local env = require("@std.env")
local fs = require("@std.fs")
local native = require("@std.fs.native")
local process = require("@std.process")
local random = require("@std.random")
local sandbox = require("@std.sandbox")
local signal = require("@std.signal")
local time = require("@std.time")

-- Never called: a built program links the modules it requires by name, and the box requires these.
local function linked() return { server, wire, sandbox } end
local _ = linked

---@class std.bridge.internal.host
local host = {}

-- Two 32-bit polynomial hashes (the SDK computes the same, in doubles, without bit operators).
function host.hash(text)
  local a, b = 5381, 52711
  for i = 1, #text do
    local c = text:byte(i)
    a = (a * 33 + c) % 4294967296
    b = (b * 31 + c + 7) % 4294967296
  end
  return ("%08x%08x"):format(a, b)
end

local function nonempty(name)
  local value = env.get(name)
  if value and value ~= "" then return value end
  return nil
end

-- luna's cache directory, as `luna.cmd.build.runtime.cache_dir` makes it (the SDK copies this one too): on
-- Windows `%LOCALAPPDATA%/luna/cache`, with `/` for the separators.
local function cache_dir()
  local cache = nonempty("LUNA_CACHE_DIR")
  if cache then return cache end
  local base = nonempty("XDG_CACHE_HOME")
  if base then return base .. "/luna" end
  local home, local_app = nonempty("HOME"), nonempty("LOCALAPPDATA")
  if home and not local_app then return home .. "/.cache/luna" end
  if local_app then return (local_app:gsub("\\", "/")) .. "/luna/cache" end
  return (env.get("HOME") or "") .. "/.cache/luna"
end

-- `$XDG_RUNTIME_DIR`, else `<luna's cache>/run` (`cache` given: as if LUNA_CACHE_DIR were it).
function host.runtime_dir(cache)
  local xdg = not cache and nonempty("XDG_RUNTIME_DIR")
  if xdg then return xdg end
  return (cache or cache_dir()) .. "/run"
end

--- The key of a project root in the hash: `\\` is `/`, and a drive letter is lower case (a Windows path has
--- both ways, and the host and the SDK must name the same directory).
---@param root string
---@return string
function host.root_key(root)
  local key = root:gsub("\\", "/")
  return (key:gsub("^(%a):", function(drive) return drive:lower() .. ":" end))
end

--- The directory of the app whose project is `root`.
---@param root string
---@return string
function host.dir(root) return host.runtime_dir() .. "/luna-bridge-" .. host.hash(host.root_key(root)) end

--- The same, as a host started with `LUNA_CACHE_DIR=cache` and no `XDG_RUNTIME_DIR` finds it.
---@param root string
---@param cache string
---@return string
function host.dir_for(root, cache)
  return host.runtime_dir(cache) .. "/luna-bridge-" .. host.hash(host.root_key(root))
end

-- Linux has /proc; macOS and Windows answer through the core (fs's `process_start`).
host.windows = package.config:sub(1, 1) == "\\"
local has_proc = io.open("/proc/self/stat", "rb")
if has_proc then has_proc:close() end

--- The start time of the process `pid` as text, which tells it from another process that reused the pid: field
--- 22 of its `/proc/<pid>/stat` (clock ticks since boot) on Linux, the kernel's start time on macOS, the creation
--- time on Windows (see fs's native `process_start`).
---@param pid integer|string
---@return string? start
function host.starttime(pid)
  if not has_proc then return native.process_start(tonumber(pid) or -1) end
  -- (io, not fs.read: a file of /proc has no size to read by)
  local file = io.open("/proc/" .. tostring(pid) .. "/stat", "rb")
  local stat = file and file:read("*a")
  if file then file:close() end
  local rest = stat and stat:match("^.*%)%s+(.*)$")
  if not rest then return nil end
  local index = 0
  for word in rest:gmatch("%S+") do
    index = index + 1
    if index == 20 then return word end
  end
  return nil
end

--- Whether a process is the one `pid` and `start` name. A client that cannot say who it is (`0`: the SDK on
--- Windows has no pid of its own in plain Lua) is taken for alive; its box ends with its goodbye.
---@param pid integer|string
---@param start string
---@return boolean
function host.process_alive(pid, start)
  if tostring(pid) == "0" or tostring(start) == "0" then return true end
  return host.starttime(pid) == tostring(start)
end

--- Whether a client is gone. A client that names its process (`pid` and `start`) is gone when that process is. One
--- that cannot (`0`: the SDK on Windows, plain Lua with no pid of its own) holds its request pipe open for as long as
--- it lives, so it is gone when that pipe, once connected, has broken (`fifo:gone()`, Windows only).
---@param client {pid: string|integer, start: string, base: string}
---@return boolean
function host.client_gone(client)
  if tostring(client.pid) ~= "0" and tostring(client.start) ~= "0" then
    return not host.process_alive(client.pid, client.start)
  end
  local pipe = fs.fifo(client.base .. ".req")
  if not pipe then return false end
  local gone = pipe.gone ~= nil and pipe:gone() or false
  pipe:close()
  return gone
end

--- Whether a host runs in `dir` (its pid file names a live process: the pid and its start time, so that a
--- process that reuses the pid is not taken for the host).
---@param dir string
---@return boolean
function host.alive(dir)
  local text = fs.read(dir .. "/pid")
  local pid, start
  if text then pid, start = text:match("^(%d+) (.+)$") end
  return pid ~= nil and host.process_alive(pid, start)
end

local function hex(bytes) return (bytes:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end

-- The directory of a host that starts: it is made complete (with its pid file) beside the real one and renamed
-- into place, so a directory that exists always names its host and nobody sees one half made. A directory
-- that a dead host left is replaced under a lock (a directory made by mkdir, which only one starter holds);
-- a live one is never touched. Returns true (ours), false (another host serves) or nil and why.
local function claim(dir)
  local parent = dir:match("^(.*)/[^/]+$")
  assert(fs.mkdir(parent, { parents = true, mode = "700" }))
  local me = env.pid()
  local prepared = ("%s.%d.new"):format(dir, me)
  fs.remove(prepared, { recursive = true })
  assert(fs.mkdir(prepared, { mode = "700" }))
  assert(fs.chmod(prepared, "700"))
  assert(fs.write(prepared .. "/pid", ("%d %s"):format(me, host.starttime(me) or "0"), { mode = "600" }))
  local lock = dir .. ".lock"
  for _ = 1, 100 do
    if fs.rename(prepared, dir) then return true end
    if host.alive(dir) then
      fs.remove(prepared, { recursive = true })
      return false
    end
    if fs.mkdir(lock, { mode = "700" }) then
      local ok = host.alive(dir)
      if not ok then
        local dead = ("%s.%d.dead"):format(dir, me)
        if fs.rename(dir, dead) then fs.remove(dead, { recursive = true }) end
      end
      fs.remove(lock, { recursive = true })
      if ok then
        fs.remove(prepared, { recursive = true })
        return false
      end
    else
      -- a lock nobody has released for a long time belongs to a starter that died
      local info = fs.stat(lock)
      if info and os.time() - info.mtime > 30 then fs.remove(lock, { recursive = true }) end
      time.sleep(0.05)
    end
  end
  fs.remove(prepared, { recursive = true })
  return nil, "cannot take " .. dir
end

local function thread_main(dir, id, cfg)
  local box_lib = require("@std.sandbox")
  if cfg.paths then package.path = cfg.paths .. package.path end
  local box, err = box_lib.new({
    path = true,
    name = "=luna.bridge",
    internal = { "bridge.internal.server", "bridge.internal.wire" },
  })
  if not box then return "cannot make the box: " .. tostring(err) end
  -- (`luna.run`'s code is compiled with the box's own loadstring, so it runs in the box: the server is @std
  -- code and runs with the real globals, which that code must never get)
  local reason, message = box:run(
    'local o = ...; o.loadstring = loadstring; return require("@std.bridge.internal.server").run(o)', {
      dir = dir, id = id, engine = cfg.engine, log = cfg.log, dev = cfg.dev,
    })
  box:close()
  return reason or ("the box failed: " .. tostring(message))
end

--- Serves the app of `opts.root` until its last client leaves (when `opts.grace` is set) or it is told to
--- stop. Returns `"running"` when another host serves it already.
---@param opts table `root`, `paths` (a `package.path` prefix), `dev`, `grace` (seconds; nil: never ends), `stderr` (log to stderr)
---@return string? result
function host.serve(opts)
  local dir = host.dir(opts.root)
  -- (LUNA_BRIDGE_GRACE changes the grace period, for tests and for slow shutdowns)
  if opts.grace then opts.grace = tonumber(env.get("LUNA_BRIDGE_GRACE") or "") or opts.grace end
  local claimed, problem = claim(dir)
  if claimed == nil then error(problem, 0) end
  if not claimed then return "running" end
  local token = hex(random.bytes(16))
  local logfile = dir .. "/log"
  local function log(text)
    local f = fs.open(logfile, "a", { mode = "600" })
    if f then
      f:write(text, "\n")
      f:close()
    end
    if opts.stderr then io.stderr:write("luna bridge: ", text, "\n") end
  end
  assert(fs.mkfifo(dir .. "/connect", "600"))
  -- The host holds the connect pipe open before the token exists: a client writes its hello as soon as it reads the
  -- token, and a FIFO that nobody has open forgets what was written to it (a hello written in the gap was lost, and
  -- the client waited for an answer that never came).
  local connect = assert(fs.fifo(dir .. "/connect"))
  -- (atomic: a client that sees the file must read all of the token, never the empty file a plain write leaves for a moment)
  assert(fs.write(dir .. "/token", token, { mode = "600", atomic = true }))
  local clients, count, idle_since = {}, 0, async.now()
  local function shutdown()
    fs.remove(dir, { recursive = true })
    os.exit(0)
  end
  signal.on("TERM", shutdown)
  signal.on("INT", shutdown)
  log("serving " .. opts.root)

  if opts.grace then
    async.spawn(function()
      while true do
        async.sleep(0.25)
        if count == 0 and async.now() - idle_since >= opts.grace then
          log("no clients: leaving")
          shutdown()
        end
      end
    end)
  end

  -- A client that dies without saying goodbye (a crash, a kill) is noticed here: it is sent a goodbye, which
  -- closes its box and its handles, and the grace period counts from the last one.
  async.spawn(function()
    while true do
      async.sleep(1)
      for id, client in pairs(clients) do
        if not client.dropped and host.client_gone(client) then
          client.dropped = true
          log("client " .. id .. " is gone: dropping it")
          local pipe = fs.fifo(client.base .. ".req")
          if pipe then
            -- (a Windows pipe's server end writes toward the client: the box notices the break by itself)
            local frame = not host.windows and wire.frame({ kind = "bye" })
            if frame then pipe:write(frame) end
            pipe:close()
          end
        end
      end
    end
  end)

  if opts.dev then
    assert(fs.write(dir .. "/gen", "0"))
  end
  if opts.dev and opts.paths_dir then
    async.spawn(function()
      local watcher = fs.watch(opts.paths_dir, { recursive = true })
      if not watcher then return end
      local generation = 0
      while true do
        local events = watcher:wait(1)
        if events and #events > 0 then
          generation = generation + 1
          -- (a box may be reading the file: Windows refuses the replacement then, so it is tried again)
          for _ = 1, 20 do
            if fs.write(dir .. "/gen", tostring(generation)) then break end
            async.sleep(0.05)
          end
          log("modules changed: reload " .. generation)
        end
      end
    end)
  end

  local function accept(line)
    local token_in, id, version, pid, start = line:match("^(%x+) (%x+) (%S+) (%d+) (.+)$")
    if not token_in or token_in ~= token or #id < 8 or #id > 32 then
      log("refused a connection")
      return
    end
    if clients[id] then return end
    local base = dir .. "/c" .. id
    local ok = fs.mkfifo(base .. ".req", "600") and fs.mkfifo(base .. ".res", "600")
      and fs.write(base .. ".ready", ("%012d"):format(0), { mode = "600" })
    if not ok then
      log("cannot make the pipes of " .. id)
      return
    end
    local task, message = async.thread({ name = "bridge " .. id }, thread_main, dir, id,
      { paths = opts.paths, engine = version, log = true, dev = opts.dev })
    if not task then
      log("cannot start the client " .. id .. ": " .. tostring(message))
      return
    end
    clients[id], count = { task = task, pid = pid, start = start, base = base }, count + 1
    log("client " .. id .. " (" .. version .. ") joined")
    async.spawn(function()
      local done, reason = pcall(task.wait, task)
      log("client " .. id .. " left: " .. tostring(reason or done))
      clients[id], count = nil, count - 1
      for _, suffix in ipairs({ ".req", ".res", ".ready", ".open" }) do fs.remove(base .. suffix) end
      if count == 0 then idle_since = async.now() end
    end)
  end

  local buffer = ""
  while true do
    assert(async.readable(connect:fd()))
    local chunk = connect:read(4096)
    if chunk and chunk ~= "" then
      buffer = buffer .. chunk
      while true do
        local line, rest = buffer:match("^([^\n]*)\n(.*)$")
        if not line then break end
        buffer = rest
        if #line <= 256 then accept(line) end
      end
      if #buffer > 256 then buffer = "" end
    end
  end
end

--- Starts `argv` as a host in the background and waits until it serves `root`.
---@param root string
---@param argv string[] the command that serves without `--detach`
---@param vars? table<string, string> variables for the host (default: `LUNA_BRIDGE_CHILD=1`)
---@return boolean ok
---@return string? message
function host.detach(root, argv, vars)
  local dir = host.dir(root)
  if host.alive(dir) then return true end
  vars = vars or { LUNA_BRIDGE_CHILD = "1" }
  local child, err = process.spawn(argv,
    { detach = true, cwd = root, env = vars, stdin = "null", stdout = "null", stderr = "null" })
  if not child then return false, tostring(err) end
  for _ = 1, 100 do
    if host.alive(dir) then return true end
    time.sleep(0.1)
  end
  return false, "the host did not start"
end

--- The command line of a bundled host (`luna-linux-amd64 serve [--dev] [--detach]`): serves the project in the
--- current directory. Returns the exit code.
---@param args string[] the program's `arg`
---@return integer code
function host.main(args)
  if args[1] ~= "serve" then
    io.stderr:write("usage: luna-<os>-<arch> serve [--dev] [--detach]\n")
    return 2
  end
  local dev, detach = false, false
  for i = 2, #args do
    if args[i] == "--dev" then
      dev = true
    elseif args[i] == "--detach" then
      detach = true
    else
      io.stderr:write("luna bridge: unknown flag ", args[i], "\n")
      return 2
    end
  end
  local root = assert(fs.realpath("."))
  local child = env.get("LUNA_BRIDGE_CHILD") == "1"
  if detach and not child then
    local argv = { env.executable(), "serve" }
    if dev then argv[#argv + 1] = "--dev" end
    local ok, message = host.detach(root, argv, { LUNA_BRIDGE_CHILD = "1" })
    if not ok then
      io.stderr:write("luna bridge: ", tostring(message), "\n")
      return 1
    end
    return 0
  end
  local result = host.serve({ root = root, dev = dev, grace = (detach or child) and 10 or nil, stderr = not child })
  if result == "running" then io.stdout:write("a host serves this project already\n") end
  return 0
end

return host

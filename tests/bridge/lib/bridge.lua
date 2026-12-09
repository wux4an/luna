-- Helpers of the bridge's end-to-end tests: a project with luna's SDK in it, a host started as `luna bridge
-- serve`, engines (the stand-in Lua) that run scripts against it. Every wait has a deadline.
local host = require("@std.bridge.internal.host")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local time = require("@std.time")
local engine = require("lib.engine")

local bridge = {}

bridge.LUNA = engine.LUNA

---Waits until `fn()` is true, for up to `timeout` seconds; raises with `what` otherwise.
function bridge.wait(fn, what, timeout)
  local deadline = time.monotonic() + (timeout or 40)
  while time.monotonic() < deadline do
    local value = fn()
    if value then return value end
    time.sleep(0.02)
  end
  error("timed out waiting for " .. what, 2)
end

---A program's output with Unix line ends (a Lua built for Windows writes CRLF).
function bridge.text(text)
  return (text:gsub("\r\n", "\n"))
end

local Project = {}
Project.__index = Project

---A project (temp dir, its own cache) where `luna bridge init` ran. `files` are written under the root.
function bridge.project(files)
  local root = assert(fs.realpath(assert(fs.temp_dir({ prefix = "lb-" }))))
  local cache = assert(fs.realpath(assert(fs.temp_dir({ prefix = "lbc-" }))))
  local self = setmetatable({ root = root, cache = cache, hosts = {} }, Project)
  local result = assert(process.run({ bridge.LUNA, "bridge", "init", root },
    { env = { LUNA_CACHE_DIR = cache, LUNA_LANG = "en" }, clear_env = true }))
  assert(result.code == 0, result.stderr)
  for name, text in pairs(files or {}) do assert(fs.write(root .. "/" .. name, text, { parents = true })) end
  return self
end

function Project:vars(extra)
  local vars = engine.system_vars()
  vars.LUNA_CACHE_DIR, vars.LUNA, vars.LUNA_LANG = self.cache, bridge.LUNA, "en"
  for key, value in pairs(extra or {}) do vars[key] = value end
  return vars
end

---The host's directory.
function Project:dir() return host.dir_for(self.root, self.cache) end

---Starts `luna bridge serve [args]` in the foreground and waits until it serves.
function Project:serve(args, vars)
  local cmd = { bridge.LUNA, "bridge", "serve" }
  for _, arg in ipairs(args or {}) do cmd[#cmd + 1] = arg end
  local child = assert(process.spawn(cmd, {
    cwd = self.root,
    env = self:vars(vars),
    clear_env = true,
    stdin = "null",
    stdout = "pipe",
    stderr = "stdout",
    group = true,
  }))
  self.hosts[#self.hosts + 1] = child
  bridge.wait(function() return fs.exists(self:dir() .. "/token") end, "the host to serve")
  return child
end

---Runs an engine script (its text) in the project: stdout, stderr and the exit code.
function Project:engine(code, opts)
  opts = opts or {}
  local path = self.root .. "/" .. (opts.name or "engine.lua")
  assert(fs.write(path, "package.path = './?/init.lua;' .. package.path\n" .. code))
  return engine.run({ opts.name or "engine.lua" },
    { cwd = self.root, vars = self:vars(opts.vars), timeout = opts.timeout })
end

---Starts an engine script without waiting for it.
function Project:engine_start(code, name)
  local path = self.root .. "/" .. name
  assert(fs.write(path, "package.path = './?/init.lua;' .. package.path\n" .. code))
  return assert(process.spawn({ engine.lua(), name }, {
    cwd = self.root, env = self:vars(), clear_env = true, stdin = "null", stderr = "stdout",
  }))
end

---Stops every host and removes the directories.
function Project:close()
  for _, child in ipairs(self.hosts) do
    pcall(function() child:kill("KILL") end)
    pcall(function() child:wait() end)
  end
  -- (a detached host is found by its pid file)
  local pid = fs.read(self:dir() .. "/pid")
  if pid then pcall(process.kill, tonumber(pid:match("%d+")), "KILL") end
  fs.remove(self.root, { recursive = true })
  fs.remove(self.cache, { recursive = true })
end

---Runs `fn(project)` and always closes the project.
function bridge.with(files, fn)
  local project = bridge.project(files)
  local ok, err = pcall(fn, project)
  if not ok then
    -- (what the host said is the first thing a failure needs, and it is gone with the project)
    local log = fs.read(project:dir() .. "/log")
    if log then err = tostring(err) .. "\n  the host's log:\n    " .. log:gsub("\n", "\n    ") end
  end
  project:close()
  if not ok then error(err, 0) end
end

return bridge

-- @std.process: run other programs (internals/specs/std-process.md). A mixed
-- module: this file is the API; spawning, pipes, waiting and signals are in
-- the native core (src/std/process/native.c, @std.process.native).
--
-- A command is an array of strings, {program, args...}: no shell is ever
-- involved. Functions that can fail return `nil, message, code`
-- (internals/specs/std-conventions.md); wrong arguments raise.
local env = require("@std.env")
local core = require("@std.process.native")

---@class std.process
local process = {}

-- execvp's default when PATH is unset.
local DEFAULT_PATH = "/usr/local/bin:/bin:/usr/bin"

local function arg_error(n, func, expected, value)
  error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected, type(value)), 4)
end

-- The command, checked: a programming error raises; an empty command or a
-- NUL in an argument is `invalid` (returned).
local function check_command(func, cmd)
  if type(cmd) ~= "table" then
    arg_error(1, func, "table", cmd)
  end
  for i = 1, #cmd do
    if type(cmd[i]) ~= "string" then
      error(("process.%s: arguments must be strings (#%d is a %s)"):format(func, i, type(cmd[i])), 3)
    end
  end
  if #cmd == 0 or cmd[1] == "" then
    return nil, ("process.%s: empty command"):format(func)
  end
  for i = 1, #cmd do
    if cmd[i]:find("\0", 1, true) then
      return nil, ("process.%s: argument #%d contains a NUL byte"):format(func, i)
    end
  end
  return true
end

local STREAMS_OUT = { capture = true, inherit = true, null = true }

local OPTIONS = {
  run = {
    cwd = true,
    env = true,
    clear_env = true,
    stdin = true,
    stdout = true,
    stderr = true,
    timeout = true,
    grace = true,
  },
  output = { cwd = true, env = true, clear_env = true, stdin = true, stderr = true, timeout = true, grace = true },
  spawn = {
    cwd = true,
    env = true,
    clear_env = true,
    stdin = true,
    stdout = true,
    stderr = true,
    detach = true,
    group = true,
    files = true,
  },
  exec = { cwd = true, env = true, clear_env = true },
}

local function check_options(func, opts, spawn)
  if opts == nil then
    return {}
  end
  if type(opts) ~= "table" then
    arg_error(2, func, "table", opts)
  end
  local allowed = OPTIONS[func]
  for key in pairs(opts) do
    if not allowed[key] then
      error(("process.%s: unknown option %q"):format(func, tostring(key)), 3)
    end
  end
  local function bad(name, value, expected)
    error(("process.%s: invalid %s %s (%s)"):format(func, name, tostring(value), expected), 4)
  end
  if opts.cwd ~= nil and type(opts.cwd) ~= "string" then bad("cwd", opts.cwd, "a string") end
  if opts.env ~= nil and type(opts.env) ~= "table" then bad("env", opts.env, "a table") end
  if opts.stdin ~= nil and type(opts.stdin) ~= "string" then
    bad("stdin", opts.stdin, "a string, \"inherit\" or \"null\"")
  end
  if opts.stdin == "pipe" and not spawn then
    bad("stdin", opts.stdin, "\"pipe\" is only for process.spawn")
  end
  for _, name in ipairs({ "stdout", "stderr" }) do
    local value = opts[name]
    if value ~= nil and not (STREAMS_OUT[value] or (spawn and value == "pipe")
        or (name == "stderr" and value == "stdout")) then
      bad(name, value, "\"capture\", \"inherit\", \"null\"" .. (spawn and ", \"pipe\"" or "")
        .. (name == "stderr" and " or \"stdout\"" or ""))
    end
  end
  for _, name in ipairs({ "timeout", "grace" }) do
    local value = opts[name]
    if value ~= nil and (type(value) ~= "number" or value < 0 or value ~= value) then
      bad(name, value, "seconds, 0 or more")
    end
  end
  if opts.files ~= nil then
    if type(opts.files) ~= "table" or #opts.files > 64 then bad("files", opts.files, "a list of at most 64 descriptors") end
    for _, fd in ipairs(opts.files) do
      if type(fd) ~= "number" or fd % 1 ~= 0 or fd < 0 then bad("files", fd, "descriptors (integers)") end
    end
  end
  if opts.env then
    for name, value in pairs(opts.env) do
      if type(name) ~= "string" or name == "" or name:find("[=%z]") then
        bad("env name", name, "a variable name")
      end
      if value ~= false and (type(value) ~= "string" or value:find("\0", 1, true)) then
        bad("env value for " .. name, value, "a string without NUL, or false")
      end
    end
  end
  return opts
end

-- The child's environment as sorted "NAME=value" strings, or nil to
-- inherit Luna's; and the PATH used to find the program.
local function environment(opts)
  if not opts.env and not opts.clear_env then
    return nil, os.getenv("PATH")
  end
  local vars = opts.clear_env and {} or env.all()
  for name, value in pairs(opts.env or {}) do
    vars[name] = value or nil
  end
  local list = {}
  for name, value in pairs(vars) do
    list[#list + 1] = name .. "=" .. value
  end
  table.sort(list)
  return list, vars.PATH
end

-- The program's path: as given when it has a '/', else looked up in PATH.
local function resolve(func, program, path)
  if program:find("/", 1, true) then
    return program
  end
  local found = core.which(program, path or DEFAULT_PATH)
  if not found then
    return nil, ("process.%s: %s: not found in PATH"):format(func, program), "not_found"
  end
  return found
end

-- Spawns `cmd`: -> child, input | nil, message, code
local function start(func, cmd, opts, modes)
  local ok, invalid = check_command(func, cmd)
  if not ok then
    return nil, invalid, "invalid"
  end
  local envp, path = environment(opts)
  local program, err, code = resolve(func, cmd[1], path)
  if not program then
    return nil, err, code
  end
  local child
  child, err, code = core.spawn(program, cmd, envp, opts.cwd, modes[1], modes[2], modes[3],
    modes.group, opts.detach, "process." .. func, opts.files)
  if not child then
    return nil, err, code
  end
  return child
end

-- The stdin mode of run/output: a string is fed through a pipe.
local function stdin_mode(opts)
  local stdin = opts.stdin
  if stdin == nil or stdin == "null" then
    return "null", nil
  elseif stdin == "inherit" then
    return "inherit", nil
  end
  return "capture", stdin -- a pipe fed with the string
end

---@class std.process.result
---@field ok boolean exited with status 0
---@field code integer? the exit status, nil when killed by a signal
---@field signal string? "KILL", "TERM"... when killed by a signal
---@field timed_out boolean stopped by `timeout`
---@field stdout string captured output ("" when not captured)
---@field stderr string
---@field duration number seconds
---@field pid integer

---@class std.process.options
---@field cwd? string directory to run in
---@field env? table<string, string|false> merged over the current environment; false removes
---@field clear_env? boolean start from an empty environment (plus `env`)
---@field stdin? string a string to feed, "inherit" or "null" (default)
---@field stdout? "capture"|"inherit"|"null"
---@field stderr? "capture"|"inherit"|"null"|"stdout"
---@field timeout? number seconds; the program and everything it started are stopped
---@field grace? number seconds between TERM and KILL (default 1)

---@class std.process.spawn_options
---@field cwd? string directory to run in
---@field env? table<string, string|false> merged over the current environment; false removes
---@field clear_env? boolean start from an empty environment (plus `env`)
---@field stdin? string a string to feed, "inherit", "null" (default) or "pipe" (child:write)
---@field stdout? "capture"|"inherit"|"null"|"pipe"
---@field stderr? "capture"|"inherit"|"null"|"stdout"|"pipe"
---@field timeout? number seconds; the program and everything it started are stopped
---@field grace? number seconds between TERM and KILL (default 1)
---@field detach? boolean
---@field group? boolean
---@field files? integer[]

-- With @std.async loaded (never required here: a program without tasks
-- links nothing more), a child's waits go through the event loop. The core
-- does each wait in steps: a step that would block answers false, the
-- descriptors ({fd, "r" | "w", ...}) and the seconds left, and the wait for
-- them is async's; the next step goes on where the last one stopped.
local methods = core.methods
---@type table<string, function> the core's methods, which take a step as their last argument
local blocking = {
  communicate = methods.communicate,
  wait = methods.wait,
  read = methods.read,
  write = methods.write,
  lines = methods.lines,
}
local line_step = methods.line_step
methods.line_step = nil

local function pack(...) return { n = select("#", ...), ... } end

-- Calls step(true), then step("more") while it would wait.
local function in_steps(async, step)
  local r = pack(step(true))
  while r[1] == false do
    local wants, seconds = r[2], r[3]
    if #wants == 0 then
      async.sleep(seconds or 0)
    else
      async.ready(wants, seconds) -- a timeout: the next step sees the deadline
    end
    r = pack(step("more"))
  end
  return unpack(r, 1, r.n)
end

function methods.communicate(self, input, timeout, grace, func)
  local async = package.loaded["@std.async"]
  if not async then return blocking.communicate(self, input, timeout, grace, func) end
  return in_steps(async, function(step) return blocking.communicate(self, input, timeout, grace, func, step) end)
end

function methods.wait(self, timeout, func)
  local async = package.loaded["@std.async"]
  if not async then return blocking.wait(self, timeout, func) end
  return in_steps(async, function(step) return blocking.wait(self, timeout, func, step) end)
end

function methods.read(self, n, timeout)
  local async = package.loaded["@std.async"]
  if not async then return blocking.read(self, n, timeout) end
  return in_steps(async, function(step) return blocking.read(self, n, timeout, step) end)
end

function methods.write(self, data)
  local async = package.loaded["@std.async"]
  if not async then return blocking.write(self, data) end
  return in_steps(async, function(step) return blocking.write(self, data, step) end)
end

-- In a task, call the iterator by hand: Lua 5.1 cannot wait inside a for
-- iterator (internals/specs/std-async.md).
function methods.lines(self)
  local async = package.loaded["@std.async"]
  if not async then return blocking.lines(self) end
  local function step() return line_step(self) end
  return function() return in_steps(async, step) end
end

local function run(func, cmd, opts)
  local mode, input = stdin_mode(opts)
  local stdout = opts.stdout or "capture"
  local stderr = opts.stderr or "capture"
  local child, err, code = start(func, cmd, opts, {
    mode,
    stdout,
    stderr,
    group = opts.timeout ~= nil and opts.timeout > 0,
  })
  if not child then
    return nil, err, code
  end
  input = input or (mode == "capture" and "" or nil)
  if not package.loaded["@std.async"] then
    return child:communicate(input, opts.timeout, opts.grace or 1, "process." .. func)
  end
  -- A task cancelled meanwhile stops its program.
  local r = pack(pcall(child.communicate, child, input, opts.timeout, opts.grace or 1, "process." .. func))
  if not r[1] then
    child:kill("KILL")
    blocking.wait(child)
    error(r[2], 0)
  end
  return unpack(r, 2, r.n)
end

--- Runs a program to its end and returns how it went, whatever its exit
--- status; `nil, message, code` only if it could not run (`not_found`,
--- `permission`, `invalid`). Output is captured, stdin is empty, by default.
---
--- ```lua no-run
--- local r = assert(process.run({"make", "-j4"}, {cwd = "build", timeout = 600}))
--- if not r.ok then io.stderr:write(r.stderr) end
--- ```
---@param cmd string[]
---@param opts? std.process.options
---@return std.process.result? result
---@return string? err
---@return string? code
function process.run(cmd, opts)
  opts = check_options("run", opts)
  return run("run", cmd, opts)
end

-- The first lines of stderr, for a failure message.
local function stderr_head(text)
  local lines = {}
  for line in (text or ""):gmatch("[^\n]+") do
    lines[#lines + 1] = line
    if #lines == 5 then
      break
    end
  end
  return #lines > 0 and ":\n" .. table.concat(lines, "\n") or ""
end

--- The output of a program that exits with 0. Any other end is an error:
--- `exit` (the message ends with the first lines of stderr) or `timeout`.
---
--- ```lua no-run
--- local branch = assert(process.output({"git", "branch", "--show-current"}))
--- ```
---@param cmd string[]
---@param opts? std.process.options without stdout (it is the result)
---@return string? stdout
---@return string? err
---@return string? code
function process.output(cmd, opts)
  opts = check_options("output", opts)
  local r, err, code = run("output", cmd, opts)
  if not r then
    return nil, err, code
  end
  local name = cmd[1]
  if r.timed_out then
    return nil, ("process.output: %s: timed out after %s s%s"):format(name, opts.timeout,
      stderr_head(r.stderr)), "timeout"
  end
  if not r.ok then
    local how = r.code and ("exited with code %d"):format(r.code) or ("was killed by signal %s"):format(r.signal)
    return nil, ("process.output: %s %s%s"):format(name, how, stderr_head(r.stderr)), "exit"
  end
  return r.stdout
end

--- Starts a program and returns at once with a handle to wait on, kill
--- or talk to: `stdin = "pipe"` and `stdout = "pipe"` connect them to
--- `child:write` and `child:read`/`child:lines`; captured streams fill the
--- result of `child:wait`. Unless `detach`, a handle that is collected (or
--- still running when Luna exits) stops its program. `group` runs it in
--- its own process group: `kill` then reaches everything it started, and
--- Ctrl-C is still forwarded to it. `files` passes descriptors: the child
--- has the first as 3, the next as 4… (a listening socket for workers, as
--- systemd's LISTEN_FDS).
---
--- ```lua no-run
--- local child = assert(process.spawn({"sort"}, {stdin = "pipe", stdout = "pipe"}))
--- child:write("b\na\n")
--- child:close_stdin()
--- for line in child:lines() do print(line) end
--- assert(child:wait())
--- ```
---@param cmd string[]
---@param opts? std.process.spawn_options
---@return std.process.child? child
---@return string? err
---@return string? code
function process.spawn(cmd, opts)
  opts = check_options("spawn", opts, true)
  local mode = opts.stdin == "pipe" and "pipe" or stdin_mode(opts)
  if type(opts.stdin) == "string" and not ({ null = true, inherit = true, pipe = true })[opts.stdin] then
    error("process.spawn: stdin must be \"inherit\", \"null\" or \"pipe\" (use process.run to feed a string)", 2)
  end
  if opts.group and opts.detach then
    error("process.spawn: group and detach cannot be used together (detach is a group of its own)", 2)
  end
  return start("spawn", cmd, opts, {
    mode,
    opts.stdout or "capture",
    opts.stderr or "capture",
    group = opts.group == true,
  })
end

---@class std.process.child A running program (`process.spawn`).
---@field pid integer
---@field write fun(self: std.process.child, data: string): true?, string?, string? to stdin = "pipe"; blocks until written
---@field close_stdin fun(self: std.process.child): true the program sees the end of its input
---@field read fun(self: std.process.child, n?: integer, timeout?: number): string?, string?, string? from stdout = "pipe": up to n bytes, waiting at most timeout seconds (then nil, message, "timeout"); nil at the end
---@field lines fun(self: std.process.child): fun(): string? the lines of stdout = "pipe" (raises on a read error)
---@field wait fun(self: std.process.child, timeout?: number): std.process.result?, string?, string? at most `timeout` seconds (0: only asks), then nil, message, `timeout` if still running
---@field kill fun(self: std.process.child, signal?: string|integer): true?, string?, string? "TERM" by default
---@field running fun(self: std.process.child): boolean

--- Replaces the current program (`execve`); returns only on failure.
--- Pending output is flushed first.
---
--- ```lua
--- process.exec({"vim", file})
--- ```
---@param cmd string[]
---@param opts? {cwd?: string, env?: table<string, string|false>, clear_env?: boolean}
---@return nil
---@return string? err
---@return string? code
function process.exec(cmd, opts)
  opts = check_options("exec", opts)
  local ok, invalid = check_command("exec", cmd)
  if not ok then
    return nil, invalid, "invalid"
  end
  local envp, path = environment(opts)
  local program, err, code = resolve("exec", cmd[1], path)
  if not program then
    return nil, err, code
  end
  return core.exec(program, cmd, envp, opts.cwd, "process.exec")
end

--- The path `PATH` resolves `name` to (a name with a `/` is returned as is).
---
--- ```lua no-run
--- if not process.which("git") then error("git is required") end
--- ```
---@param name string
---@return string? path
---@return string? err
---@return string? code `not_found`
function process.which(name)
  if type(name) ~= "string" then
    arg_error(1, "which", "string", name)
  end
  return resolve("which", name, os.getenv("PATH"))
end

--- Sends a signal (a name such as `"TERM"`, the default, or a number) to
--- a process. Signal 0 only checks that the process exists.
---@param pid integer
---@param signal? string|integer
---@return true? ok
---@return string? err
---@return string? code `not_found` when there is no such process
function process.kill(pid, signal)
  if type(pid) ~= "number" then
    arg_error(1, "kill", "number", pid)
  end
  return core.kill(pid, signal or "TERM")
end

return process

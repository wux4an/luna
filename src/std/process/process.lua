-- Runs other programs, with their arguments as a list and never through a
-- shell. Output is captured without deadlocks, and a timeout stops the program
-- and everything it started.
--
-- A command is an array of strings: `{program, arg1, arg2, ...}`. A program with
-- a `/` is a path; any other name is searched in `PATH`. Functions that can fail
-- return `nil, message, code`. A program that exits with a non-zero status is not
-- a failure of [`run`]: its result says how it went. [`output`] treats it as one.
-- Wrong arguments and unknown options raise.
--
-- # Examples
--
-- ```lua no-run
-- local process = require("@std.process")
-- local branch = assert(process.output({"git", "branch", "--show-current"}))
-- local r = assert(process.run({"make", "-j4"}, {cwd = "build", timeout = 600}))
-- if not r.ok then io.stderr:write(r.stderr) end
-- ```
--
-- # Topics
--
-- ## Running programs
-- - [`run`]
-- - [`output`]
-- - [`spawn`]
-- - [`exec`]
--
-- ## Programs and processes
-- - [`which`]
-- - [`kill`]
--
-- ## Results and children
-- - [`std.process.result`]
-- - [`std.process.child`]
--
-- ## Options
-- - [`std.process.options`]
-- - [`std.process.spawn_options`]

-- (Developer note: the native core is src/std/process/native.c (@std.process.native);
-- the spec is internals/specs/std-process.md.)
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
    foreground = true,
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
  if opts.foreground ~= nil and type(opts.foreground) ~= "boolean" then bad("foreground", opts.foreground, "a boolean") end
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
  -- The tests' reach record (internals/specs/test-selection.md) follows luna through an empty
  -- environment too: a program that is not luna never reads it, and nobody else sets it.
  local reach = env.get("LUNA_REACH")
  if reach and reach ~= "" then vars.LUNA_REACH = reach end
  -- Windows: a program started without SYSTEMROOT cannot load the system's libraries, so `clear_env` keeps that one.
  if opts.clear_env and package.config:sub(1, 1) == "\\" then
    local root = env.get("SYSTEMROOT")
    if root and root ~= "" then vars.SYSTEMROOT = root end
  end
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
  if program:find("/", 1, true) or program:find("\\", 1, true) or program:find("^%a:") then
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
    modes.group, opts.detach, "process." .. func, opts.files, modes.foreground)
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

--- How a program ended, as [`run`] and `child:wait()` return it.
---
--- A stream that was not captured is `""`.
---
--- # Examples
---
--- ```lua no-run
--- local r = assert(process.run({"ls", "missing"}))
--- local ok = r.ok --> false
--- local code = r.code --> 2
--- ```
---@class std.process.result
---@field ok boolean whether the program exited with status `0`
---@field code integer? the exit status, or nil when a signal killed the program
---@field signal string? the name of the signal that killed the program, such as `"KILL"`
---@field signal_number integer? the number of that signal (`9` for `"KILL"`), nil unless a signal killed the program
---@field timed_out boolean whether `timeout` stopped the program
---@field stdout string the output the program wrote to stdout
---@field stderr string the output the program wrote to stderr
---@field duration number the time the program ran, in seconds
---@field cpu number the CPU time the program used (user plus system), in seconds
---@field pid integer the process id of the program

--- Options of [`run`] and [`output`]: how the program runs, and what happens to its streams.
---
--- # Examples
---
--- ```lua no-run
--- local r = assert(process.run({"make"}, {cwd = "build", stdin = "inherit", timeout = 600, grace = 2}))
--- ```
---@class std.process.options
---@field cwd? string the directory to run in; the current directory by default
---@field env? table<string, string|false> variables merged over the current environment; `false` removes one
---@field clear_env? boolean whether to start from an empty environment, plus `env`; `false` by default
---@field stdin? string a string to feed, `"inherit"` to share Luna's input, or `"null"` (the default)
---@field stdout? "capture"|"inherit"|"null" `"capture"` (default) keeps it; `"inherit"` shares Luna's; `"null"` drops it
---@field stderr? "capture"|"inherit"|"null"|"stdout" as `stdout`; `"stdout"` merges the output into stdout
---@field timeout? number seconds before the program and everything it started are stopped; none by default
---@field grace? number seconds between `TERM` and `KILL` when stopping; `1` by default

--- Options of [`spawn`]: how the program runs and what happens to its streams.
---
--- # Examples
---
--- ```lua no-run
--- local child = assert(process.spawn({"sort"}, {stdin = "pipe", stdout = "pipe", group = true}))
--- ```
---@class std.process.spawn_options
---@field cwd? string the directory to run in; the current directory by default
---@field env? table<string, string|false> variables merged over the current environment; `false` removes one
---@field clear_env? boolean whether to start from an empty environment, plus `env`; `false` by default
---@field stdin? string `"inherit"`, `"null"` (default), or `"pipe"` for `child:write()`
---@field stdout? "capture"|"inherit"|"null"|"pipe" as in [`std.process.options`]; `"pipe"` connects `child:read()` and `child:lines()`
---@field stderr? "capture"|"inherit"|"null"|"stdout"|"pipe" as `stdout`; `"stdout"` merges the output into stdout
---@field detach? boolean `true` keeps a collected child running; `false` by default
---@field group? boolean `true` gives the program a process group; `false` by default
---@field foreground? boolean `true` gives the program's group the terminal while it runs (needs `group` and `stdin = "inherit"`, or `spawn` raises), so it can read the keyboard and change the terminal's mode; `false` by default
---@field files? integer[] descriptors passed to the program as 3, 4, and so on, at most 64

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

--- Runs a program to its end, and returns how it went, whatever its exit status.
---
--- Output is captured, and stdin is empty, unless the options say otherwise. A
--- program with a `timeout` runs in a process group of its own, so the timeout
--- stops everything it started.
---
--- # Examples
---
--- ```lua no-run
--- local r = assert(process.run({"make", "-j4"}, {cwd = "build", timeout = 600}))
--- if not r.ok then io.stderr:write(r.stderr) end
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` only when the program could not run:
---
--- - `not_found`: the program is not in `PATH`, and its name has no `/`.
--- - `permission`: the program's file cannot be run.
--- - `invalid`: the command is empty, or an argument holds a NUL byte.
---
--- # Notes
---
--- - Feeds stdin and reads stdout and stderr together, so large data in either direction does not deadlock.
---@param cmd string[] the program and its arguments; no shell is involved
---@param opts? std.process.options the options; every field is optional
---@return std.process.result? result how the program ended
---@return string? message why it could not run
---@return string? code a stable code (see Errors)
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

--- Returns the output of a program that exits with 0.
---
--- Any other end is an error: `exit`, with the first lines of stderr in the
--- message, or `timeout`.
---
--- # Examples
---
--- ```lua no-run
--- local branch = assert(process.output({"git", "branch", "--show-current"}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `exit`: the program ended with a non-zero status, or a signal.
--- - `timeout`: the program ran longer than `timeout`, and it was stopped.
--- - `not_found`, `permission`, `invalid`: as [`run`] returns them.
---
--- # Raises
---
--- Raises if `opts` has `stdout`: the output is the result.
---@param cmd string[] the program and its arguments
---@param opts? std.process.options the options of [`run`], except `stdout`
---@return string? stdout the output the program wrote to stdout
---@return string? message why it failed; ends with the first lines of stderr
---@return string? code a stable code (see Errors)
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

--- Starts a program and returns at once, with a child to wait for, kill or talk to.
---
--- With `stdin = "pipe"`, `child:write()` and `child:read()` talk to the program: `stdout = "pipe"`
--- connects its output. Captured streams fill the result of `child:wait()`. A child
--- that is collected, or still running when Luna exits, is stopped unless `detach` is set.
---
--- # Examples
---
--- ```lua no-run
--- local child = assert(process.spawn({"sort"}, {stdin = "pipe", stdout = "pipe"}))
--- child:write("b\na\n")
--- child:close_stdin()
--- for line in child:lines() do print(line) end
--- assert(child:wait())
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`, with the codes [`run`] returns: `not_found`,
--- `permission` and `invalid`.
---
--- # Foreground
---
--- On a terminal, only the foreground process group may read the keyboard or
--- change the terminal's mode: any other is stopped by `SIGTTIN` or `SIGTTOU`.
--- A program started with `group = true` is in a group of its own, so one that
--- talks to the terminal (a prompt, a raw-mode program, an editor) needs
--- `foreground = true` with `stdin = "inherit"`: its group owns the terminal
--- until it ends, and Luna takes it back (only if the group still has it: Luna
--- never takes the terminal from whoever holds it when Luna is in the
--- background). The terminal's Ctrl-C then reaches only that group, not Luna:
--- when the program dies of `INT`, Luna may end the same way. Ctrl-Z stops the
--- program's group, not Luna: like a shell does, Luna then takes the terminal
--- back and stops itself, so that the shell that started Luna sees the job
--- stopped; when the shell continues Luna, it gives the terminal to the
--- program again and continues it. Without a terminal, or when Luna itself is
--- in the background, `foreground` does nothing.
---
--- ```lua no-run
--- local child = assert(process.spawn({"luna", "run", "ask.lua"}, {
---   stdin = "inherit", stdout = "inherit", stderr = "inherit", group = true, foreground = true,
--- }))
--- local result = assert(child:wait())
--- ```
---
--- # Raises
---
--- Raises if `group` and `detach` are both set, if `foreground` is set without `group` or without `stdin = "inherit"`, or if `stdin` is a
--- string other than `"inherit"`, `"null"` or `"pipe"`.
---@param cmd string[] the program and its arguments
---@param opts? std.process.spawn_options the options; every field is optional
---@return std.process.child? child the running program
---@return string? message why it could not start
---@return string? code a stable code (see Errors)
function process.spawn(cmd, opts)
  opts = check_options("spawn", opts, true)
  local mode = opts.stdin == "pipe" and "pipe" or stdin_mode(opts)
  if type(opts.stdin) == "string" and not ({ null = true, inherit = true, pipe = true })[opts.stdin] then
    error("process.spawn: stdin must be \"inherit\", \"null\" or \"pipe\" (use process.run to feed a string)", 2)
  end
  if opts.group and opts.detach then
    error("process.spawn: group and detach cannot be used together (detach is a group of its own)", 2)
  end
  if opts.foreground and not opts.group then
    error("process.spawn: foreground needs group (the terminal is given to the program's group)", 2)
  end
  if opts.foreground and opts.stdin ~= "inherit" then
    error("process.spawn: foreground needs stdin = \"inherit\" (the terminal is what the program reads)", 2)
  end
  return start("spawn", cmd, opts, {
    mode,
    opts.stdout or "capture",
    opts.stderr or "capture",
    group = opts.group == true,
    foreground = opts.foreground == true,
  })
end

--- A program that [`spawn`] started, and that Luna still tracks.
---
--- Its methods talk to the program: `write` and `close_stdin` feed stdin, `read`
--- and `lines` read stdout, and `wait` and `kill` end it.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- child:write("hello\n")
--- child:close_stdin()
--- local result = assert(child:wait())
--- ```
---@class std.process.child
---@field pid integer the process id of the program
--- Writes `data` to the program's stdin, and returns `true`.
---
--- The program must have been started with `stdin = "pipe"`. The call blocks until the data is written.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- assert(child:write("hello\n"))
--- child:close_stdin()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the write fails, for example when the program no longer reads its
--- input: `code` tells why.
---@field write fun(self: std.process.child, data: string): true?, string?, string? writes to stdin
--- Closes the program's stdin, so the program sees the end of its input.
---
--- The program must have been started with `stdin = "pipe"`.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- child:close_stdin()
--- ```
---@field close_stdin fun(self: std.process.child): true closes stdin
--- Reads up to `n` bytes of the program's stdout, waiting at most `timeout` seconds.
---
--- The program must have been started with `stdout = "pipe"`. The result is `nil` at the end of the
--- output.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- local chunk, message, code = child:read(1024, 5)
--- if code == "timeout" then child:kill() end
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `timeout`: the program wrote nothing within `timeout` seconds.
---@field read fun(self: std.process.child, n?: integer, timeout?: number): string?, string?, string? reads from stdout
--- Returns an iterator over the lines of the program's stdout, without their line endings.
---
--- The program must have been started with `stdout = "pipe"`. The iterator raises on a read error.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- for line in child:lines() do print(line) end
--- ```
---@field lines fun(self: std.process.child): fun(): string? the lines of stdout
--- Waits for the program to end, and returns its result.
---
--- With `timeout`, it waits at most that many seconds; `0` only asks. When the program is still running
--- then, it returns `nil`, a message and `"timeout"`, and the program keeps running.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- local result = assert(child:wait(10))
--- local ok = result.ok --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `timeout`: the program is still running after `timeout` seconds.
---@field wait fun(self: std.process.child, timeout?: number): std.process.result?, string?, string? the result
--- Sends `signal` to the program, and returns `true`.
---
--- The default signal is `"TERM"`. A name such as `"KILL"`, or a number, may be given.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- assert(child:kill("KILL"))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the signal cannot be sent: `code` tells why.
---@field kill fun(self: std.process.child, signal?: string|integer): true?, string?, string? sends `signal`
--- Returns `true` if the program is still running.
---
--- # Examples
---
--- ```lua no-run
--- # local child ---@type std.process.child
--- local still = child:running()
--- ```
---@field running fun(self: std.process.child): boolean whether the program is still running

--- The options of [`exec`]: the directory and the environment, as in [`std.process.options`].
---@class std.process.exec_options
---@field cwd? string the directory to run in; the current directory by default
---@field env? table<string, string|false> variables merged over the current environment; `false` removes one
---@field clear_env? boolean whether to start from an empty environment, plus `env`; `false` by default

--- Replaces the current program with `cmd`, and returns only if that fails.
---
--- Pending output is flushed first.
---
--- # Examples
---
--- ```lua no-run
--- assert(process.exec({"vim", "notes.txt"}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the program cannot start, with the codes
--- [`run`] returns: `not_found`, `permission` and `invalid`.
---@param cmd string[] the program and its arguments
---@param opts? std.process.exec_options
---@return nil
---@return string? message why the program could not start
---@return string? code a stable code (see Errors)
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

--- Returns the path that `PATH` resolves `name` to.
---
--- A `name` with a `/` is returned as it is. Only regular files that can be run are found.
---
--- # Examples
---
--- ```lua
--- process.which("/bin/sh") --> "/bin/sh"
--- process.which("no-such-program") --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `name` is not found in `PATH`.
---@param name string the program's name, or its path
---@return string? path the absolute path of the program
---@return string? message why it was not found
---@return string? code `not_found` when `name` is not in `PATH`
function process.which(name)
  if type(name) ~= "string" then
    arg_error(1, "which", "string", name)
  end
  return resolve("which", name, os.getenv("PATH"))
end

--- Sends a signal to a process. Signal `0` only checks that the process exists.
---
--- # Examples
---
--- ```lua no-run
--- local child = assert(process.spawn({"sleep", "60"}))
--- assert(process.kill(child.pid, "TERM"))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: no process has `pid`.
--- - `permission`: the caller may not signal the process.
---@param pid integer the process id
---@param signal? string|integer the signal, as a name such as `"TERM"` or as a number; `"TERM"` by default
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function process.kill(pid, signal)
  if type(pid) ~= "number" then
    arg_error(1, "kill", "number", pid)
  end
  return core.kill(pid, signal or "TERM")
end

return process

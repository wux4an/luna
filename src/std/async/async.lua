-- @std.async: tasks, waits and cancellation (internals/specs/std-async.md).
-- Tasks are coroutines; a function that waits has the same signature in a
-- task and out of one: in a task it yields to the scheduler, in the main
-- code it runs the event loop until its own wait is over. Every task
-- belongs to a group or to the program, cancellation and timeouts are
-- scopes, and no failure is lost.
local core = require("@std.async.native")

local yield_state = debug.getregistry()["luna.yield"]
-- A thread's state (async.thread): signals are the program's main state's.
local in_thread = debug.getregistry()["luna.thread"] == true
local MARK, raw_resume = yield_state.mark, yield_state.resume
local co_create, co_status, co_yield = coroutine.create, coroutine.status, coroutine.yield
local now = core.now

---@class std.async
local async = {}

local function pack(...) return { n = select("#", ...), ... } end

-- A duration in seconds: a number, not NaN, not negative (infinite is
-- "never"). `level` is where the error points.
local function check_seconds(value, n, func, level)
  if type(value) ~= "number" or value ~= value or value < 0 then
    error(("bad argument #%d to '%s' (seconds expected, got %s)"):format(n, func, tostring(value)), level + 1)
  end
end

-- Errors -----------------------------------------------------------------------

-- What a cancelled task gets at its wait: an error value with code
-- "cancelled" (and the scope that cancelled it, for timeouts).
---@class std.async.cancelled
---@field code "cancelled"
---@field reason string
---@field scope std.async.Scope?
local Cancelled = {}
Cancelled.__index = Cancelled
Cancelled.__tostring = function(self) return "cancelled: " .. tostring(self.reason) end

local function cancelled_error(reason, scope)
  return setmetatable({ code = "cancelled", reason = reason or "cancelled", scope = scope }, Cancelled)
end

---Whether an error is a cancellation (do not swallow it: let it reach the
---task's top or its scope).
---@param err any
---@return boolean
---@return_cast err std.async.cancelled
function async.is_cancelled(err)
  return getmetatable(err) == Cancelled
end

-- The loop's state -----------------------------------------------------------------

local CANCEL = {} -- the first value a wait is fired with when its task is cancelled
local poller = assert(core.poller())
-- Tasks to resume, in order: a queue with explicit ends (a table emptied
-- from the front has holes, and # is not defined on it).
local ready, ready_head, ready_tail = {}, 1, 0
local timers = {} -- a binary heap of {at, wait}
local readers, writers = {}, {} -- fd -> wait
local watched = {} -- fd -> what the poller watches ("r", "w", "rw")
local live = {} -- task -> true, the tasks not done
local live_count = 0
local next_id = 0

---@class std.async.Task
---@field name string
---@field status "ready"|"waiting"|"running"|"done"
---@field package waiters table[]
---@field package results table?
---@field package error any
---@field package co thread? its coroutine (none for the main code)
---@field package scope std.async.Scope?
local Task = {}
Task.__index = Task

-- The main code: a task without a coroutine (it pumps the loop to wait).
local main_task = setmetatable({ name = "main", status = "running", scopes = {}, shield = 0 }, Task)
local current = main_task

-- The timers' heap: each entry knows its place (`entry.i`), so a timer
-- that is cancelled leaves at once (a connection's idle timeout cancelled
-- thousands of times a second would otherwise stay until it is due).
local function heap_swap(a, b)
  local ea, eb = timers[a], timers[b]
  timers[a], timers[b] = eb, ea
  eb.i, ea.i = a, b
end

local function heap_up(i)
  while i > 1 do
    local parent = math.floor(i / 2)
    if timers[parent].at <= timers[i].at then break end
    heap_swap(parent, i)
    i = parent
  end
end

local function heap_down(i)
  local n = #timers
  while true do
    local smallest, l, r = i, i * 2, i * 2 + 1
    if l <= n and timers[l].at < timers[smallest].at then smallest = l end
    if r <= n and timers[r].at < timers[smallest].at then smallest = r end
    if smallest == i then break end
    heap_swap(smallest, i)
    i = smallest
  end
end

local function heap_push(entry)
  local i = #timers + 1
  timers[i] = entry
  entry.i = i
  heap_up(i)
end

-- Takes `entry` out of the heap (if it is still there).
local function heap_remove(entry)
  local i = entry.i
  if not i or timers[i] ~= entry then return end
  entry.i = nil
  local n = #timers
  if i == n then
    timers[n] = nil
    return
  end
  local last = timers[n]
  timers[n] = nil
  timers[i] = last
  last.i = i
  heap_up(i)
  heap_down(last.i)
end

local function heap_pop()
  local top = timers[1]
  heap_remove(top)
  return top
end

local function make_ready(task, results)
  task.status = "ready"
  task.resume_with = results
  ready_tail = ready_tail + 1
  ready[ready_tail] = task
end

-- Fires a wait: its task goes on with these values (once).
local function fire(wait, ...)
  if wait.fired then return end
  wait.fired = true
  if wait.cleanup then wait.cleanup() end
  wait.results = pack(...)
  local task = wait.task
  if task.waiting == wait then task.waiting = nil end
  if task.co then
    make_ready(task, wait.results)
  end
end

-- A timer that fires `wait` at `at` with `...` (cancellable: the entry is
-- marked dead).
local function add_timer(at, wait, ...)
  local entry = { at = at, wait = wait, values = pack(...) }
  heap_push(entry)
  return function() heap_remove(entry) end
end

-- A timer that calls fn at `at` (a timeout cancelling its scope).
local function add_callback(at, fn)
  local entry = { at = at, fn = fn }
  heap_push(entry)
  return function() heap_remove(entry) end
end

-- Queues of waits (channels, semaphores, events): first come, first
-- served. An entry leaves its queue when its wait fires, whatever fires it
-- (a cancellation, another case of a select).
local function enqueue(queue, wait, entry)
  entry = entry or {}
  entry.wait = wait
  queue[#queue + 1] = entry
  return function()
    for i = 1, #queue do
      if queue[i] == entry then
        table.remove(queue, i)
        return
      end
    end
  end
end

-- -> the first entry whose wait has not fired, taken out of the queue.
local function dequeue(queue)
  while queue[1] do
    local entry = table.remove(queue, 1)
    if not entry.wait.fired then return entry end
  end
end

-- Fires an entry's wait; a select's case also gets its index first.
local function wake(entry, ...)
  if entry.index then
    fire(entry.wait, entry.index, ...)
  else
    fire(entry.wait, ...)
  end
end

-- Tells the poller what is awaited on fd now: true, or nil, message, code
-- (a descriptor epoll refuses, like a regular file or /dev/null).
local function update_poller(fd)
  local want = (readers[fd] and "r" or "") .. (writers[fd] and "w" or "")
  local had = watched[fd]
  if want == (had or "") then return true end
  local ok, message, code = poller:set(fd, want:find("r") ~= nil, want:find("w") ~= nil, had ~= nil)
  if not ok then return nil, message, code end
  watched[fd] = want ~= "" and want or nil
  return true
end

-- Waits ---------------------------------------------------------------------------

local pump

-- A wait's description (`what` may be a function that makes it).
local function describe(wait)
  local what = wait and wait.what
  if type(what) == "function" then
    what = what()
    wait.what = what
  end
  return what
end

-- The current task waits: `register(wait)` installs what will fire it and
-- returns a clean-up (or false, message, code when it cannot: then that is
-- the result, at once). Returns the values it is fired with; a
-- cancellation is raised here (never between two waits).
---@return any ...
local function suspend(register, what)
  local task = current
  if task.cancel_pending and task.shield == 0 then
    local err = task.cancel_pending
    task.cancel_pending = nil
    error(err, 0)
  end
  if task.co and not core.yieldable() then
    error("async: cannot wait inside a for iterator or a metamethod (Lua 5.1 cannot yield there): "
      .. "call the iterator by hand, `local x = next_item() while x do ... end`", 0)
  end
  local wait = { task = task, what = what }
  local cleanup, message, code = register(wait)
  if cleanup == false then return nil, message, code end -- it could not even start
  wait.cleanup = cleanup
  task.waiting = wait
  task.status = "waiting"
  local results
  if task.co then
    results = pack(co_yield(MARK, wait))
  else
    results = pack(pcall(pump, wait))
    if not results[1] then
      if not wait.fired then
        wait.fired = true
        if wait.cleanup then wait.cleanup() end
      end
      if task.waiting == wait then task.waiting = nil end
      task.status = "running"
      error(results[2], 0)
    end
    table.remove(results, 1)
    results.n = results.n - 1
  end
  task.status = "running"
  if results[1] == CANCEL then
    error(results[2], 0)
  end
  return unpack(results, 1, results.n)
end

-- Records a cancellation that will reach the task at its next wait. When
-- one is pending already, the outer scope's wins: the inner scope drops
-- only its own when it ends. A cancellation without a scope (task:cancel)
-- is the outermost.
local function scope_depth(task, scope)
  if scope == nil then return 0 end
  for i, s in ipairs(task.scopes) do
    if s == scope then return i end
  end
  return 0
end

local function set_pending(task, err)
  local pending = task.cancel_pending
  if pending == nil or scope_depth(task, err.scope) < scope_depth(task, pending.scope) then
    task.cancel_pending = err
  end
end

-- Cancels a task: at its wait now, or at its next wait (shielded or
-- running).
local function cancel_task(task, err)
  if task.status == "done" then return end
  if task.waiting and task.shield == 0 then
    fire(task.waiting, CANCEL, err)
  else
    set_pending(task, err)
  end
end

-- Tasks ---------------------------------------------------------------------------

local finish

local function run_ready()
  while ready_head <= ready_tail do
    local task = ready[ready_head]
    ready[ready_head] = nil
    ready_head = ready_head + 1
    if task.status == "ready" then
      local previous = current
      current = task
      task.status = "running"
      local args = task.resume_with
      task.resume_with = nil
      local r
      if args then
        r = pack(raw_resume(task.co, unpack(args, 1, args.n)))
      else
        r = pack(raw_resume(task.co, unpack(task.args, 1, task.args.n)))
      end
      current = previous
      if not r[1] then
        -- A thread's task reports where the thread failed.
        finish(task, false, r[2], task.thread_trace or debug.traceback(task.co, tostring(r[2])))
      elseif co_status(task.co) == "dead" then
        finish(task, true, pack(unpack(r, 2, r.n)))
      elseif r[2] ~= MARK then
        local message = "async: a task yielded outside a wait (coroutine.yield in a task's own body)"
        finish(task, false, message, message)
      end
    end
  end
end

-- The groups a task reports to, and the scopes it belongs to.
local function remove_from_scopes(task)
  for _, scope in ipairs(task.scopes) do scope.members[task] = nil end
end

finish = function(task, ok, value, trace)
  task.status = "done"
  live[task] = nil
  live_count = live_count - 1
  remove_from_scopes(task)
  if ok then
    task.results = value
  else
    task.error, task.trace = value, trace
  end
  local waiters = task.waiters
  task.waiters = {}
  local observed = #waiters > 0 or task.group ~= nil
  for _, entry in ipairs({ unpack(waiters) }) do wake(entry) end
  if task.group then task.group:child_done(task) end
  if not ok and not observed and not async.is_cancelled(value) then
    io.stderr:write(("async: task %q failed: %s\n"):format(task.name, tostring(trace or value)))
  end
end

local function new_task(fn, args, opts)
  next_id = next_id + 1
  local task = setmetatable({
    name = opts.name or ("task " .. next_id),
    id = next_id,
    co = co_create(fn),
    args = args,
    status = "ready",
    waiters = {},
    shield = 0,
    group = opts.group,
    scopes = {},
  }, Task)
  -- It belongs to every scope of its parent (cancellation reaches it),
  -- unless it is detached.
  for _, scope in ipairs(opts.detached and {} or current.scopes) do
    task.scopes[#task.scopes + 1] = scope
    scope.members[task] = true
    if scope.cancelled then set_pending(task, scope.error) end
  end
  if opts.scope then
    task.scopes[#task.scopes + 1] = opts.scope
    opts.scope.members[task] = true
  end
  live[task] = true
  live_count = live_count + 1
  ready_tail = ready_tail + 1
  ready[ready_tail] = task
  return task
end

---Starts a task: `fn(...)` runs concurrently with the code that started
---it; `opts.name` names it (messages and `async.tasks()`). It belongs to
---the program: its error, if nobody waits for it, is reported on stderr.
---It belongs to the scopes of the code that started it (a timeout or a
---cancellation around that code reaches it too), unless `opts.detached`:
---for work a module keeps going for later calls (a server's handshakes),
---which it then stops itself.
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local task = async.spawn(function(url) return http.fetch(url) end, url)
---local res = task:wait()
---```
---@param fn function|{name?: string, detached?: boolean}
---@param ... any
---@return std.async.Task
function async.spawn(fn, ...)
  local opts = {}
  if type(fn) == "table" then
    opts = fn
    fn = select(1, ...)
    return new_task(fn, pack(select(2, ...)), opts)
  end
  if type(fn) ~= "function" then
    error(("bad argument #1 to 'spawn' (function expected, got %s)"):format(type(fn)), 2)
  end
  return new_task(fn, pack(...), opts)
end

---Waits for the task and returns what it returned; its error is raised.
---@return any ...
function Task:wait()
  if self.status ~= "done" then
    suspend(function(wait) return enqueue(self.waiters, wait) end, "task " .. self.name)
  end
  if self.error ~= nil then
    error(self.error, 0)
  end
  return unpack(self.results, 1, self.results.n)
end

---Cancels the task: it gets a "cancelled" error at its current (or next)
---wait.
---@param reason? string
function Task:cancel(reason)
  cancel_task(self, cancelled_error(reason))
end

---Whether the task has ended.
---@return boolean
function Task:done()
  return self.status == "done"
end

-- The loop ------------------------------------------------------------------------

-- Fires the timers that are due; -> seconds until the next one, or nil.
local function run_timers()
  local t = now()
  while timers[1] do
    local entry = timers[1]
    if entry.dead or (entry.wait and entry.wait.fired) then
      heap_pop()
    elseif entry.at <= t then
      heap_pop()
      if entry.fn then
        entry.fn()
      else
        fire(entry.wait, unpack(entry.values, 1, entry.values.n))
      end
    else
      return entry.at - t
    end
  end
  return nil
end

local function has_watched()
  return next(watched) ~= nil
end

-- Signals: @std.signal runs a handler at the next instruction of the main
-- thread, which may be in the middle of the scheduler; so a handler only
-- marks its signal as arrived and writes to the waker (an eventfd), which
-- wakes the poller, and the loop delivers it between two turns.
local signal_waiting = {} -- name -> queue of waits
local signal_arrived = {} -- name -> true: arrived, not delivered yet
local waker -- the eventfd, once a signal is awaited
local waker_watched = false

-- The poller watches the waker while some task waits for a signal (so a
-- main code waiting for one is not a deadlock).
local function update_waker()
  local want = false
  for _, queue in pairs(signal_waiting) do
    if #queue > 0 then
      want = true
      break
    end
  end
  if want ~= waker_watched then
    assert(poller:set(waker, want, false, waker_watched))
    watched[waker] = want and "r" or nil
    waker_watched = want
  end
end

-- Wakes every task waiting for a signal that arrived; one that arrived with
-- nobody waiting is kept for the next wait.
local function deliver_signals()
  for name, queue in pairs(signal_waiting) do
    if signal_arrived[name] and #queue > 0 then
      signal_arrived[name] = nil
      local entry = dequeue(queue)
      while entry do
        wake(entry, name)
        entry = dequeue(queue)
      end
    end
  end
end

-- One turn: the ready tasks, then the timers and descriptors (waiting
-- when there is nothing ready). `target`: the main code's wait, for the
-- deadlock message.
local function step(target)
  run_ready()
  local timeout = run_timers()
  if target and target.fired then return end
  if ready_head <= ready_tail then
    timeout = 0
  end
  if not timeout and not has_watched() then
    if ready_head <= ready_tail then return end
    if target and not target.fired then
      error(("async: deadlock: the main code waits for %s and no task, timer or descriptor can wake it")
        :format(describe(target) or "something"), 0)
    end
    return
  end
  local fds, events = assert(poller:wait(timeout or -1))
  for i, fd in ipairs(fds) do
    local e = events[i]
    if fd == waker then
      core.drain(waker)
    else
      if e:find("r") and readers[fd] then fire(readers[fd], fd, "r") end
      if e:find("w") and writers[fd] then fire(writers[fd], fd, "w") end
    end
  end
  deliver_signals()
  run_timers()
end

-- Runs the loop until the main code's wait is fired.
pump = function(wait)
  while not wait.fired do
    step(wait)
  end
  return unpack(wait.results, 1, wait.results.n)
end
yield_state.pump = function(wait) return pump(wait) end

-- Sleeping and descriptors ----------------------------------------------------------------

---Waits `seconds` (other tasks run meanwhile). `async.sleep(0)` lets the
---others run once.
---
---```lua
---async.sleep(0.5)
---```
---@param seconds number
function async.sleep(seconds)
  check_seconds(seconds, 1, "sleep", 2)
  suspend(function(wait) return add_timer(now() + seconds, wait) end, ("sleep %gs"):format(seconds))
end

-- Waits for the first of `list` ({fd, "r" | "w", ...}) to be ready: fd and
-- its mode, or nil, message, code ("timeout", or the poller's refusal).
---@return integer|nil, string?, string?
local TIMEOUT_MESSAGES = {
  ready = "async.ready: timeout",
  readable = "async.readable: timeout",
  writable = "async.writable: timeout",
}

local function wait_fds(list, timeout, func)
  if type(list) ~= "table" or #list == 0 then
    error(("bad argument #1 to '%s' (a descriptor and a mode expected)"):format(func), 3)
  end
  for i = 1, #list, 2 do
    local fd, mode = list[i], list[i + 1]
    if type(fd) ~= "number" then
      error(("bad argument #1 to '%s' (a descriptor expected, got %s)"):format(func, type(fd)), 3)
    end
    if mode ~= "r" and mode ~= "w" then
      error(('bad argument #1 to \'%s\' (descriptor %d: "r" or "w" expected, got %s)')
        :format(func, fd, tostring(mode)), 3)
    end
    if (mode == "r" and readers or writers)[fd] then
      error(("async.%s: descriptor %d is already awaited by another task"):format(func, fd), 3)
    end
  end
  if timeout ~= nil then check_seconds(timeout, 2, func, 3) end
  -- What the task waits for, described only when someone asks (a dump, a
  -- deadlock): waits on sockets happen thousands of times a second.
  local function what()
    local parts = {}
    for i = 1, #list, 2 do parts[#parts + 1] = ("%d%s"):format(list[i], list[i + 1]) end
    return ("%s %s"):format(func, table.concat(parts, " "))
  end
  return suspend(function(wait)
    local added = {}
    local function undo()
      for _, at in ipairs(added) do
        if at[1][at[2]] == wait then
          at[1][at[2]] = nil
          update_poller(at[2])
        end
      end
    end
    for i = 1, #list, 2 do
      local fd, waits = list[i], list[i + 1] == "r" and readers or writers
      waits[fd] = wait
      added[#added + 1] = { waits, fd }
      local ok, message, code = update_poller(fd)
      if not ok then
        undo()
        return false, message, code
      end
    end
    local cancel_timer
    if timeout then
      cancel_timer = add_timer(now() + timeout, wait, nil, TIMEOUT_MESSAGES[func], "timeout")
    end
    return function()
      undo()
      if cancel_timer then cancel_timer() end
    end
  end, what)
end

---Waits until one of the descriptors is ready: `list` is `{fd, "r" | "w",
---...}`. Returns the descriptor and its mode, or `nil, message, code`
---(`"timeout"`, or the poller's refusal, like `"permission"` for a regular
---file). For modules that do I/O (@std.process, @std.net).
---
---```lua no-run
---# local sock ---@type any
---# local pipe ---@type any
---local fd, mode = async.ready({sock, "r", pipe, "w"}, 5)
---```
---@param list (integer|string)[]
---@param timeout? number seconds
---@return integer|nil fd
---@return string mode_or_message
---@return string? code
function async.ready(list, timeout)
  return wait_fds(list, timeout, "ready")
end

---Waits until the descriptor can be read (or is closed): `true`, or `nil,
---message, code` (`"timeout"`, or the poller's refusal).
---@param fd integer
---@param timeout? number seconds
---@return true|nil ready
---@return string? message
---@return string? code
function async.readable(fd, timeout)
  local ready, message, code = wait_fds({ fd, "r" }, timeout, "readable")
  if ready == nil then return nil, message, code end
  return true
end

---Waits until the descriptor can be written: `true`, or `nil, message,
---code`.
---@param fd integer
---@param timeout? number
---@return true|nil ready
---@return string? message
---@return string? code
function async.writable(fd, timeout)
  local ready, message, code = wait_fds({ fd, "w" }, timeout, "writable")
  if ready == nil then return nil, message, code end
  return true
end

-- Scopes, timeouts, shields ------------------------------------------------------

---@class std.async.Scope
---@field package members table<table, true>
local Scope = {}
Scope.__index = Scope

local function new_scope()
  return setmetatable({ members = {}, cancelled = false }, Scope)
end

---Cancels everything running in the scope (and the tasks started in it).
---@param reason? string
function Scope:cancel(reason)
  if self.cancelled then return end
  self.cancelled = true
  self.error = cancelled_error(reason, self)
  local members = {}
  for task in pairs(self.members) do members[#members + 1] = task end
  for _, task in ipairs(members) do cancel_task(task, self.error) end
end

-- Runs fn(...) in the scope: the current task belongs to it meanwhile.
local function run_in_scope(scope, fn, ...)
  local task = current
  task.scopes[#task.scopes + 1] = scope
  scope.members[task] = true
  if scope.cancelled then set_pending(task, scope.error) end
  local r = pack(pcall(fn, ...))
  scope.members[task] = nil
  for i = #task.scopes, 1, -1 do
    if task.scopes[i] == scope then
      table.remove(task.scopes, i)
      break
    end
  end
  -- A cancellation of this scope that did not reach a wait is dropped.
  if task.cancel_pending and task.cancel_pending.scope == scope then task.cancel_pending = nil end
  return r
end

---Runs `fn` in the scope; a cancellation of the scope ends it with `nil,
---message, "cancelled"`. Other errors are raised.
---
---```lua
---local scope = async.scope()
---async.spawn(function() scope:run(long_job) end)
---scope:cancel("stop")
---```
---@param fn function
---@param ... any
---@return any ...
function Scope:run(fn, ...)
  local r = run_in_scope(self, fn, ...)
  if r[1] then return unpack(r, 2, r.n) end
  if async.is_cancelled(r[2]) and r[2].scope == self then
    return nil, "async: cancelled: " .. tostring(r[2].reason), "cancelled"
  end
  error(r[2], 0)
end

---A scope to cancel from elsewhere.
---@return std.async.Scope
function async.scope()
  return new_scope()
end

---Runs `fn(...)` with a time limit: its results, or `nil, message,
---"timeout"` when `seconds` pass first (everything inside, at any depth and
---in the tasks it started, is cancelled).
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local user, err, code = async.timeout(5, fetch_user, 1)
---```
---@param seconds number
---@param fn function
---@param ... any
---@return any ...
function async.timeout(seconds, fn, ...)
  check_seconds(seconds, 1, "timeout", 2)
  local scope = new_scope()
  local cancel_timer = add_callback(now() + seconds, function() scope:cancel("timeout") end)
  local r = run_in_scope(scope, fn, ...)
  cancel_timer()
  if r[1] then return unpack(r, 2, r.n) end
  if async.is_cancelled(r[2]) and r[2].scope == scope then
    return nil, ("async.timeout: %gs passed"):format(seconds), "timeout"
  end
  error(r[2], 0)
end

---Like `timeout`, with an absolute deadline (on `async.now()`'s clock).
---@param at number
---@param fn function
---@param ... any
---@return any ...
function async.deadline(at, fn, ...)
  if type(at) ~= "number" or at ~= at then
    error(("bad argument #1 to 'deadline' (a time expected, got %s)"):format(tostring(at)), 2)
  end
  return async.timeout(math.max(at - now(), 0), fn, ...)
end

---Runs `fn(...)` protected from cancellation (clean-up that must finish);
---a cancellation that arrives meanwhile is delivered at the next wait
---after it.
---@param fn function
---@param ... any
---@return any ...
function async.shield(fn, ...)
  local task = current
  task.shield = task.shield + 1
  local r = pack(pcall(fn, ...))
  task.shield = task.shield - 1
  if not r[1] then error(r[2], 0) end
  return unpack(r, 2, r.n)
end

---The monotonic clock, in seconds.
---@return number
function async.now()
  return now()
end

-- Groups ------------------------------------------------------------------------

---@class std.async.Group
---@field package slot_waiters table[]
---@field package waiter table?
---@field package tasks std.async.Task[]
---@field package scope std.async.Scope
---@field package ended boolean?
local Group = {}
Group.__index = Group

---Starts a task in the group.
---@param fn function
---@param ... any
---@return std.async.Task
function Group:spawn(fn, ...)
  if type(fn) ~= "function" then
    error(("bad argument #1 to 'spawn' (function expected, got %s)"):format(type(fn)), 2)
  end
  if self.ended then
    error("async: the group has ended (spawn its tasks inside async.group's function)", 2)
  end
  while self.max and self.running >= self.max do
    suspend(function(wait) return enqueue(self.slot_waiters, wait) end, "a free place in the group")
  end
  self.running = self.running + 1
  local task = new_task(fn, pack(...), { group = self, scope = self.scope })
  self.tasks[#self.tasks + 1] = task
  return task
end

---At most `n` tasks of the group run at once (`spawn` waits for a place).
---@param n integer
function Group:limit(n)
  self.max = n
end

function Group:child_done(task)
  self.running = self.running - 1
  if task.error ~= nil and not (async.is_cancelled(task.error) and task.error.scope == self.scope) then
    if self.error == nil then
      self.error = task.error
      self.scope:cancel("another task of the group failed")
    else
      -- The group raises the first error: the others are only reported.
      io.stderr:write(("async: task %q failed too: %s\n"):format(task.name, tostring(task.trace or task.error)))
    end
  end
  local slot = dequeue(self.slot_waiters)
  if slot then wake(slot) end
  if self.running == 0 and self.waiter then fire(self.waiter) end
end

local function wait_group(group)
  while group.running > 0 do
    suspend(function(wait)
      group.waiter = wait
      return function() group.waiter = nil end
    end, "the tasks of a group")
  end
end

---Runs `fn(g)`, where `g:spawn(...)` starts tasks, and waits for all of
---them. If one fails, the others are cancelled and the error is raised
---once they end. Returns each task's first result, in the order they were
---started.
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local users = async.group(function(g)
---    for _, id in ipairs(ids) do g:spawn(fetch_user, id) end
---end)
---```
---@param fn fun(g: std.async.Group)
---@return any[] results
function async.group(fn)
  local group = setmetatable({ tasks = {}, running = 0, slot_waiters = {}, scope = new_scope() }, Group)
  local r = run_in_scope(group.scope, fn, group)
  if not r[1] and group.error == nil then
    group.error = r[2]
    group.scope:cancel("the group's function failed")
  end
  -- Wait for every task, also when this task is cancelled meanwhile.
  local ok, err = pcall(wait_group, group)
  if not ok then
    group.scope:cancel(async.is_cancelled(err) and (err --[[@as std.async.cancelled]]).reason or "cancelled")
    async.shield(wait_group, group)
    group.ended = true
    error(err, 0)
  end
  group.ended = true
  if group.error ~= nil then error(group.error, 0) end
  local results = {}
  for i, task in ipairs(group.tasks) do results[i] = task.results and task.results[1] end
  return results
end

---Runs the functions concurrently and returns their first results, in
---order; the first error cancels the others and is raised.
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local a, b = async.all(function() return fetch(url_a) end, function() return fetch(url_b) end)
---```
---@param ... function
---@return any ...
function async.all(...)
  local fns = pack(...)
  local results = async.group(function(g)
    for i = 1, fns.n do g:spawn(fns[i]) end
  end)
  return unpack(results, 1, fns.n)
end

---Runs the functions concurrently; the first to end wins: its results (or
---its error) and the others are cancelled.
---@param ... function
---@return any ...
function async.race(...)
  local fns = pack(...)
  if fns.n == 0 then error("bad argument #1 to 'race' (a function expected, got no value)", 2) end
  local winner
  async.group(function(g)
    for i = 1, fns.n do
      g:spawn(function()
        local r = pack(pcall(fns[i]))
        if async.is_cancelled(r[2]) and not r[1] then return end
        if not winner then
          winner = r
          g.scope:cancel("another task won the race")
        end
      end)
    end
  end)
  if not winner then error("async.race: every function was cancelled", 2) end
  if not winner[1] then error(winner[2], 0) end
  return unpack(winner, 2, winner.n)
end

---Runs the functions concurrently and waits for all: one outcome per
---function, `{ok = true, value = …}` or `{ok = false, error = …}`.
---@param ... function
---@return {ok: boolean, value: any, error: any}[]
function async.settle(...)
  local fns = pack(...)
  local outcomes = {}
  async.group(function(g)
    for i = 1, fns.n do
      g:spawn(function()
        local ok, value = pcall(fns[i])
        outcomes[i] = ok and { ok = true, value = value } or { ok = false, error = value }
      end)
    end
  end)
  return outcomes
end

-- Channels ------------------------------------------------------------------------

local CLOSED = "async: the channel is closed"

---@class std.async.Channel
---@field capacity integer
---@field closed boolean
---@field package buffer table
---@field package head integer
---@field package tail integer
---@field package receivers table[]
---@field package senders table[]
local Channel = {}
Channel.__index = Channel

---A channel: tasks send values and others receive them, in order. With a
---capacity, sends go on until the buffer is full; without one (0), a send
---waits for its receiver. Values cannot be nil.
---
---```lua
---local jobs = async.channel(10)
---async.spawn(function()
---    for i = 1, 3 do jobs:send(i) end
---    jobs:close()
---end)
---local job = jobs:receive()
---while job do print(job) job = jobs:receive() end
---```
---@param capacity? integer 0 by default
---@return std.async.Channel
function async.channel(capacity)
  capacity = capacity or 0
  if type(capacity) ~= "number" or capacity < 0 or capacity % 1 ~= 0 then
    error(("bad argument #1 to 'channel' (a capacity expected, got %s)"):format(tostring(capacity)), 2)
  end
  return setmetatable({
    capacity = capacity,
    closed = false,
    buffer = {},
    head = 1,
    tail = 0,
    receivers = {},
    senders = {},
  }, Channel)
end

local function buffered(ch)
  return ch.tail - ch.head + 1
end

local function push(ch, value)
  ch.tail = ch.tail + 1
  ch.buffer[ch.tail] = value
end

local function shift(ch)
  local value = ch.buffer[ch.head]
  ch.buffer[ch.head] = nil
  ch.head = ch.head + 1
  return value
end

-- Sends without waiting: true, or nil, message, "closed" | "full".
local function offer(ch, value)
  if ch.closed then return nil, CLOSED, "closed" end
  local receiver = dequeue(ch.receivers)
  if receiver then
    wake(receiver, value)
    return true
  end
  if buffered(ch) < ch.capacity then
    push(ch, value)
    return true
  end
  return nil, "async: the channel is full", "full"
end

-- Receives without waiting: the value, or nil, message, "closed" | "empty".
local function take(ch)
  local sender = dequeue(ch.senders)
  if buffered(ch) > 0 then
    local value = shift(ch)
    if sender then
      push(ch, sender.value)
      wake(sender, true)
    end
    return value
  end
  if sender then
    wake(sender, true)
    return sender.value
  end
  if ch.closed then return nil, CLOSED, "closed" end
  return nil, "async: the channel is empty", "empty"
end

local function check_value(value, func)
  if value == nil then
    error(("bad argument #1 to '%s' (a value expected, got nil)"):format(func), 3)
  end
end

---Sends a value, waiting for room (or for a receiver): `true`, or `nil,
---message, "closed"` (also when the channel is closed while waiting).
---@param value any not nil
---@return true|nil sent
---@return string? message
---@return string? code
function Channel:send(value)
  check_value(value, "send")
  local ok, message, code = offer(self, value)
  if code ~= "full" then return ok, message, code end
  return suspend(function(wait) return enqueue(self.senders, wait, { value = value }) end, "send on a channel")
end

---Receives a value, waiting for one: the value, or `nil, message,
---"closed"` once the channel is closed and empty.
---@return any value
---@return string? message
---@return string? code
function Channel:receive()
  local value, message, code = take(self)
  if code ~= "empty" then return value, message, code end
  return suspend(function(wait) return enqueue(self.receivers, wait) end, "receive on a channel")
end

---Sends without waiting: `true`, or `nil, message, "full" | "closed"`.
---@param value any not nil
---@return true|nil sent
---@return string? message
---@return string? code
function Channel:try_send(value)
  check_value(value, "try_send")
  return offer(self, value)
end

---Receives without waiting: the value, or `nil, message, "empty" |
---"closed"`.
---@return any value
---@return string? message
---@return string? code
function Channel:try_receive()
  return take(self)
end

---Closes the channel: no more sends; receivers get what is buffered, then
---`nil, message, "closed"`. Tasks waiting to send get `nil, message,
---"closed"`. Closing twice does nothing.
function Channel:close()
  if self.closed then return end
  self.closed = true
  for _, queue in ipairs({ self.receivers, self.senders }) do
    local entry = dequeue(queue)
    while entry do
      wake(entry, nil, CLOSED, "closed")
      entry = dequeue(queue)
    end
  end
end

---An iterator over the values until the channel is closed. In a task, call
---it by hand: Lua 5.1 cannot wait inside a `for` iterator (in the main code
---a `for` works).
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local next_job = jobs:items()
---local job = next_job()
---while job do handle(job) job = next_job() end
---```
---@return fun(): any
function Channel:items()
  return function()
    return (self:receive())
  end
end

---Waits for the first case that is ready and returns its index and result:
---`{ch, "receive"}` gives the value (or `nil, message, "closed"`),
---`{ch, "send", value}` gives `true` (or `nil, message, "closed"`) and
---`{timeout = seconds}` gives nothing. Cases ready at once are taken in
---order.
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local which, value = async.select({{jobs, "receive"}, {quit, "receive"}, {timeout = 1}})
---```
---@param cases table[]
---@return integer index
---@return any ...
function async.select(cases)
  if type(cases) ~= "table" then
    error(("bad argument #1 to 'select' (a table of cases expected, got %s)"):format(type(cases)), 2)
  end
  local timeout, timeout_index
  for i, case in ipairs(cases) do
    if case.timeout then
      check_seconds(case.timeout, 1, "select", 3)
      timeout, timeout_index = case.timeout, i
    elseif getmetatable(case[1]) ~= Channel then
      error(("bad argument #1 to 'select' (case %d: a channel expected)"):format(i), 2)
    elseif case[2] ~= "receive" and case[2] ~= "send" then
      error(('bad argument #1 to \'select\' (case %d: "receive" or "send" expected, got %s)')
        :format(i, tostring(case[2])), 2)
    elseif case[2] == "send" then
      check_value(case[3], "select")
    end
  end
  for i, case in ipairs(cases) do
    if case[2] == "receive" then
      local value, message, code = take(case[1])
      if code ~= "empty" then return i, value, message, code end
    elseif case[2] == "send" then
      local ok, message, code = offer(case[1], case[3])
      if code ~= "full" then return i, ok, message, code end
    end
  end
  return suspend(function(wait)
    local cleanups = {}
    for i, case in ipairs(cases) do
      if case[2] == "receive" then
        cleanups[#cleanups + 1] = enqueue(case[1].receivers, wait, { index = i })
      elseif case[2] == "send" then
        cleanups[#cleanups + 1] = enqueue(case[1].senders, wait, { index = i, value = case[3] })
      end
    end
    if timeout then
      cleanups[#cleanups + 1] = add_timer(now() + timeout, wait, timeout_index)
    end
    return function()
      for _, cleanup in ipairs(cleanups) do cleanup() end
    end
  end, "select")
end

-- Semaphores, events, mutexes ---------------------------------------------------

-- Runs fn holding `lock` (a semaphore or a mutex), released even on errors.
local function with(lock, fn, ...)
  lock:acquire()
  local r = pack(pcall(fn, ...))
  lock:release()
  if not r[1] then error(r[2], 0) end
  return unpack(r, 2, r.n)
end

---@class std.async.Semaphore
---@field package available integer
---@field package size integer
---@field package waiters table[]
local Semaphore = {}
Semaphore.__index = Semaphore

---A semaphore of `n` places: at most `n` tasks hold one at a time.
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local sem = async.semaphore(5)
---sem:with(function() connect() end)   -- at most 5 at once
---```
---@param n integer
---@return std.async.Semaphore
function async.semaphore(n)
  if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then
    error(("bad argument #1 to 'semaphore' (a positive integer expected, got %s)"):format(tostring(n)), 2)
  end
  return setmetatable({ available = n, size = n, waiters = {} }, Semaphore)
end

---Takes a place, waiting for one.
function Semaphore:acquire()
  if self.available > 0 then
    self.available = self.available - 1
    return
  end
  suspend(function(wait) return enqueue(self.waiters, wait) end, "a semaphore")
end

---Takes a place if one is free: whether it did.
---@return boolean
function Semaphore:try_acquire()
  if self.available > 0 then
    self.available = self.available - 1
    return true
  end
  return false
end

---Gives a place back (to the first task waiting, if any).
function Semaphore:release()
  local entry = dequeue(self.waiters)
  if entry then
    wake(entry)
  elseif self.available >= self.size then
    error("async: the semaphore was released more times than acquired", 2)
  else
    self.available = self.available + 1
  end
end

---Runs `fn(...)` holding a place, released even when it fails.
---@param fn function
---@param ... any
---@return any ...
function Semaphore:with(fn, ...)
  return with(self, fn, ...)
end

---@class std.async.Event
---@field package flag boolean
---@field package waiters table[]
local Event = {}
Event.__index = Event

---An event: tasks wait for it until it is set; then every one goes on.
---
---```lua
---local ready = async.event()
---async.spawn(function() ready:wait() print("go") end)
---ready:set()
---```
---@return std.async.Event
function async.event()
  return setmetatable({ flag = false, waiters = {} }, Event)
end

---Sets the event: the tasks waiting go on, and later waits return at once.
function Event:set()
  if self.flag then return end
  self.flag = true
  local entry = dequeue(self.waiters)
  while entry do
    wake(entry)
    entry = dequeue(self.waiters)
  end
end

---Clears the event: later waits wait again.
function Event:clear()
  self.flag = false
end

---Whether the event is set.
---@return boolean
function Event:is_set()
  return self.flag
end

---Waits until the event is set.
function Event:wait()
  if self.flag then return end
  suspend(function(wait) return enqueue(self.waiters, wait) end, "an event")
end

---@class std.async.Mutex
---@field package owner table?
---@field package waiters table[]
local Mutex = {}
Mutex.__index = Mutex

---A mutex, for a section that waits inside (between two waits tasks never
---interleave, so code that does not wait needs none). Not reentrant.
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local mutex = async.mutex()
---mutex:with(function() read_modify_write() end)
---```
---@return std.async.Mutex
function async.mutex()
  return setmetatable({ waiters = {} }, Mutex)
end

---Takes the mutex, waiting for it. Taking it twice in one task is an error.
function Mutex:lock()
  if self.owner == current then
    error("async: this task already holds the mutex", 2)
  end
  if self.owner == nil then
    self.owner = current
    return
  end
  suspend(function(wait) return enqueue(self.waiters, wait) end, "a mutex")
end

---Takes the mutex if it is free: whether it did.
---@return boolean
function Mutex:try_lock()
  if self.owner ~= nil then return false end
  self.owner = current
  return true
end

---Gives the mutex back (to the first task waiting, if any).
function Mutex:unlock()
  if self.owner ~= current then
    error("async: the mutex is not held by this task", 2)
  end
  local entry = dequeue(self.waiters)
  self.owner = entry and entry.wait.task or nil
  if entry then wake(entry) end
end

Mutex.acquire, Mutex.release = Mutex.lock, Mutex.unlock

---Runs `fn(...)` holding the mutex, released even when it fails.
---@param fn function
---@param ... any
---@return any ...
function Mutex:with(fn, ...)
  return with(self, fn, ...)
end

-- Threads -------------------------------------------------------------------------

-- A thread's function travels as bytecode: it cannot use the locals of the
-- code around it (its upvalues would be nil there).
local function check_thread_function(fn, func, level)
  if type(fn) ~= "function" or debug.getinfo(fn, "S").what == "C" then
    error(("bad argument to '%s' (a Lua function expected, got %s)"):format(func,
      type(fn) == "function" and "a C function" or type(fn)), level + 1)
  end
  local names = {}
  for i = 1, debug.getinfo(fn, "u").nups do names[#names + 1] = (debug.getupvalue(fn, i)) end
  if #names > 0 then
    error(("async.%s: the function uses locals of the code around it (%s); require modules inside it"
      .. " and pass values as arguments"):format(func, table.concat(names, ", ")), level + 1)
  end
end

-- The body of a thread's task: waits for the thread to end, then returns
-- its results or raises its error. A cancellation stops the thread's Lua
-- code and waits for it to end.
local function await_thread(handle)
  local ok, err, message = pcall(async.readable, handle:fd())
  if ok and not err then err = message end -- refused by the poller (it never is: an eventfd)
  if not (ok and err) then
    handle:cancel()
    async.shield(async.readable, handle:fd())
    handle:result()
    error(err, 0)
  end
  local r = pack(handle:result())
  if not r[1] then
    current.thread_trace = r[3]
    error(r[2], 0)
  end
  return unpack(r, 2, r.n)
end

---Runs `fn(...)` on a thread of its own, in a Lua state of its own (for
---work that keeps the CPU busy): returns its task (`wait`, `cancel`…), or
---`nil, message, code` if the thread could not start. Arguments and
---results are copied: nil, booleans, numbers, strings and tables of those
---(shared tables and cycles kept, metatables dropped). `fn` cannot use the
---locals around it: it requires the modules it needs. Cancelling stops its
---Lua code at the next instruction. `opts.name` names the task.
---
---```lua
---local digest = async.thread(function(path)
---    local hash = require("@std.hash")
---    return hash.sha256(assert(require("@std.fs").read(path)))
---end, "big.iso"):wait()
---```
---@param fn function
---@param ... any
---@return std.async.Task|nil task
---@return string? message
---@return string? code
-- core.thread_start, with its argument errors raised at the caller (level).
local function thread_start(level, fn, ...)
  local ok, handle, message, code = pcall(core.thread_start, string.dump(fn), ...)
  if not ok then error(handle, level + 1) end
  return handle, message, code
end

local function start_thread(opts, fn, ...)
  check_thread_function(fn, "thread", 3)
  local handle, message, code = thread_start(3, fn, ...)
  if not handle then return nil, message, code end
  return new_task(await_thread, pack(handle), { name = opts.name or "thread" })
end

function async.thread(fn, ...)
  -- Not tail calls: argument errors point at async.thread's caller.
  local task, message, code
  if type(fn) == "table" then
    task, message, code = start_thread(fn, ...)
  else
    task, message, code = start_thread({}, fn, ...)
  end
  return task, message, code
end

---@class std.async.Pool
---@field package size integer
---@field package slots std.async.Semaphore
---@field package running integer
---@field package most integer
local Pool = {}
Pool.__index = Pool

---A pool of threads: `pool:run(fn, ...)` is `async.thread(fn, ...)` with at
---most `size` threads running at once (the others wait for a place).
---
---```lua
---# local url, url_a, url_b, ids, files = "u", "a", "b", {1, 2}, {"x"}
---# local http = {fetch = function(u) return u end}
---# local function fetch(u) return u end
---# local function fetch_user(id) return {id = id} end
---# local function compress(file) return file end
---# local jobs, quit = async.channel(4), async.channel(1)
---# jobs:send("job"); jobs:close()
---# local function handle() end
---# local function connect() end
---# local function read_modify_write() end
---local pool = async.threads({size = 4})
---local tasks = {}
---for i, file in ipairs(files) do tasks[i] = pool:run(compress, file) end
---```
---@param opts {size: integer}
---@return std.async.Pool
function async.threads(opts)
  local size = type(opts) == "table" and opts.size
  if type(size) ~= "number" or size < 1 or size % 1 ~= 0 then
    error(("bad argument #1 to 'threads' (size: a positive integer expected, got %s)"):format(tostring(size)), 2)
  end
  return setmetatable({ size = size, slots = async.semaphore(size), running = 0, most = 0 }, Pool)
end

-- Whether a value can be copied to a thread; -> nil, or the type that cannot.
local function uncopyable(value, seen)
  local kind = type(value)
  if kind == "table" then
    if seen[value] then return nil end
    seen[value] = true
    for k, v in pairs(value) do
      local bad = uncopyable(k, seen) or uncopyable(v, seen)
      if bad then return bad end
    end
    return nil
  end
  if kind == "nil" or kind == "boolean" or kind == "number" or kind == "string" then return nil end
  return kind
end

---Runs `fn(...)` on one of the pool's threads when there is a place: its
---task.
---@param fn function
---@param ... any
---@return std.async.Task
function Pool:run(fn, ...)
  check_thread_function(fn, "threads", 2)
  local args = pack(...)
  for i = 1, args.n do
    local bad = uncopyable(args[i], {})
    if bad then
      error(("async.threads: an argument cannot be copied to the thread: a %s cannot be copied"):format(bad), 2)
    end
  end
  local pool = self
  return async.spawn({ name = "pool thread" }, function(...)
    return pool.slots:with(function(...)
      pool.running = pool.running + 1
      pool.most = math.max(pool.most, pool.running)
      local r = pack(pcall(function(...)
        local handle = assert(thread_start(2, fn, ...))
        return await_thread(handle)
      end, ...))
      pool.running = pool.running - 1
      if not r[1] then error(r[2], 0) end
      return unpack(r, 2, r.n)
    end, ...)
  end, ...)
end

---The most threads that ran at once.
---@return integer
function Pool:peak()
  return self.most
end

-- Looking at the tasks ------------------------------------------------------------

---The tasks not done: `{name, status, waiting_for}`.
---@return {name: string, status: string, waiting_for: string?}[]
function async.tasks()
  local list = {}
  for task in pairs(live) do
    list[#list + 1] = {
      name = task.name,
      id = task.id,
      status = task.status,
      waiting_for = describe(task.waiting),
    }
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  for _, t in ipairs(list) do t.id = nil end
  return list
end

---Waits for a signal (`"TERM"`, `"INT"`, `"USR1"`…, with or without
---"SIG") and returns its name. Every task waiting for it wakes; one that
---arrives with nobody waiting is kept for the next wait. From the first
---wait on, the signal no longer has its default action (it no longer ends
---the program).
---
---```lua
---async.spawn(function() async.signal("TERM") server:close() end)
---```
---@param name string
---@return string name
function async.signal(name)
  if type(name) ~= "string" then
    error(("bad argument #1 to 'signal' (a signal name expected, got %s)"):format(type(name)), 2)
  end
  name = name:gsub("^SIG", "")
  if in_thread then
    error("async.signal: signals are handled by the program's main state, not by a thread (async.thread)", 2)
  end
  if not signal_waiting[name] then
    local signal = require("@std.signal")
    waker = waker or assert(core.waker())
    signal.on(name, function()
      signal_arrived[name] = true
      core.wake(waker)
    end)
    signal_waiting[name] = {}
  end
  if signal_arrived[name] and #signal_waiting[name] == 0 then
    signal_arrived[name] = nil
    return name
  end
  return suspend(function(wait)
    local remove = enqueue(signal_waiting[name], wait)
    update_waker()
    return function()
      remove()
      update_waker()
    end
  end, "signal " .. name)
end

---Every task with what it waits for and its traceback (also on SIGQUIT).
---@return string
function async.dump()
  local lines = {}
  for task in pairs(live) do
    lines[#lines + 1] = ("task %q (%s%s)\n%s"):format(task.name, task.status,
      task.waiting and (", waiting for " .. tostring(describe(task.waiting))) or "",
      debug.traceback(task.co, "", 0):gsub("^\n", ""))
  end
  table.sort(lines)
  return table.concat(lines, "\n")
end

-- At the end of the program ---------------------------------------------------------

local exit_policy = { action = "cancel", grace = 5, warn = true }

-- For @std code only (@std.sqlite: who holds a transaction; not part of
-- the API): the running task, the same object through pcall's worker
-- coroutines and nested calls.
---@package
function async._current()
  return current
end

-- For @std code only: the main code's task (what `_current` gives outside
-- any task).
---@package
function async._main()
  return main_task
end

---What happens to the tasks still alive when the main code ends:
---`{action = "cancel" | "wait" | "kill", grace = seconds, warn = boolean}`,
---or a function that receives them (`async.tasks()`) and returns the
---action.
---
---```lua
---async.on_exit({action = "wait"})
---```
---@param policy table|fun(tasks: table[]): string
function async.on_exit(policy)
  if type(policy) == "function" then
    exit_policy = { fn = policy, grace = 5, warn = true }
    return
  end
  if type(policy) ~= "table" then
    error("bad argument #1 to 'on_exit' (a table or a function expected)", 2)
  end
  local action = policy.action or "cancel"
  if action ~= "cancel" and action ~= "wait" and action ~= "kill" then
    error(("async.on_exit: unknown action %q (cancel, wait, kill)"):format(tostring(action)), 2)
  end
  exit_policy = { action = action, grace = policy.grace or 5, warn = policy.warn ~= false }
end

-- The first tasks by name, and how many more.
local function describe(tasks)
  local names = {}
  for i = 1, math.min(#tasks, 5) do
    local t = tasks[i]
    names[i] = ("%s%s"):format(t.name, t.waiting_for and (" (waiting for " .. t.waiting_for .. ")") or "")
  end
  if #tasks > 5 then names[#names + 1] = ("and %d more"):format(#tasks - 5) end
  return table.concat(names, ", ")
end

yield_state.on_exit = function()
  -- The tasks already woken (a cancellation the main code sent last, a
  -- value it sent) take their turn first: only what is left is "still
  -- running".
  run_ready()
  if live_count == 0 then return end
  local tasks = async.tasks()
  local action = exit_policy.action
  if exit_policy.fn then
    action = exit_policy.fn(tasks) or "cancel"
    if action ~= "cancel" and action ~= "wait" and action ~= "kill" then
      error(("async.on_exit: unknown action %q (cancel, wait, kill)"):format(tostring(action)), 0)
    end
  end
  if action == "kill" then return end
  if action == "cancel" then
    if exit_policy.warn then
      io.stderr:write(("async: %d task(s) still running at exit, cancelled: %s\n"):format(#tasks, describe(tasks)))
    end
    for task in pairs(live) do cancel_task(task, cancelled_error("the program ended")) end
  end
  local deadline = action == "cancel" and now() + exit_policy.grace or nil
  while live_count > 0 and (not deadline or now() < deadline) do
    local ok, err = pcall(step, nil)
    if not ok then
      io.stderr:write(tostring(err), "\n")
      break
    end
    if not has_watched() and #timers == 0 and ready_head > ready_tail and live_count > 0 then
      break -- nothing can wake them
    end
  end
  if live_count > 0 and exit_policy.warn then
    io.stderr:write(("async: %d task(s) did not end: %s\n"):format(live_count, describe(async.tasks())))
  end
end

-- SIGQUIT (Ctrl-\) prints the tasks, as Go does, and the program goes on;
-- only while SIGQUIT has its default action: a handler of the program's own
-- (before or after) wins.
if not in_thread then
  local signal = require("@std.signal")
  local previous = signal.on("QUIT", function() io.stderr:write(async.dump()) end)
  if previous ~= "default" then signal.restore("QUIT", previous) end
end

return async

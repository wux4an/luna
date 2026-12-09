-- Runs tasks that wait for timers, sockets, channels and signals while others run.
--
-- A task is a coroutine that the scheduler runs when it is ready. A function
-- that waits, such as [`sleep`] or [`std.async.Channel:receive`], has the same
-- signature in a task and outside one: in a task it lets the others run, and in
-- the main code it runs the loop until its own wait ends. The main code is a
-- task too, so there is no loop to start.
--
-- Every task belongs to a [`group`] or to the program. Cancellation and time
-- limits are scopes: a cancelled task gets a cancellation error at its next
-- wait. An error that nobody waits for is reported on stderr, so none is lost.
--
-- # Examples
--
-- ```lua
-- local async = require("@std.async")
-- local a, b = async.all(
--   function() async.sleep(0.01) return "first" end,
--   function() return "second" end)
-- a --> "first"
-- b --> "second"
-- local result, message, code = async.timeout(0.01, function() async.sleep(1) end)
-- code --> "timeout"
-- ```
--
-- # Topics
--
-- ## Starting and waiting for tasks
-- - [`spawn`]
-- - [`std.async.Task`]
-- - [`std.async.SpawnOptions`]
-- - [`group`]
-- - [`std.async.Group`]
-- - [`all`]
-- - [`race`]
-- - [`settle`]
--
-- ## Time and cancellation
-- - [`sleep`]
-- - [`now`]
-- - [`timeout`]
-- - [`deadline`]
-- - [`scope`]
-- - [`std.async.Scope`]
-- - [`shield`]
-- - [`is_cancelled`]
-- - [`std.async.cancelled`]
--
-- ## Passing values and coordinating
-- - [`channel`]
-- - [`std.async.Channel`]
-- - [`select`]
-- - [`semaphore`]
-- - [`std.async.Semaphore`]
-- - [`event`]
-- - [`std.async.Event`]
-- - [`mutex`]
-- - [`std.async.Mutex`]
--
-- ## Threads
-- - [`thread`]
-- - [`threads`]
-- - [`std.async.Pool`]
-- - [`std.async.PoolOptions`]
--
-- ## Waiting for the outside
-- - [`ready`]
-- - [`readable`]
-- - [`writable`]
-- - [`signal`]
--
-- ## Inspecting and ending
-- - [`tasks`]
-- - [`dump`]
-- - [`on_exit`]
-- - [`std.async.ExitPolicy`]

-- Developer notes: the scheduler is this file. Its native core
-- (src/std/async/native.c, @std.async.native) has the epoll poller, the clock
-- and the eventfd that signals wake the loop with; threads are in thread.c. The
-- runtime installs the pass-through pcall and coroutines. The spec is
-- internals/specs/std-async.md.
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
---The error of a cancelled task or scope: `code` is `"cancelled"`, and `reason` says why.
---@class std.async.cancelled
---@field code "cancelled" always `"cancelled"`
---@field reason string why it was cancelled
---@field scope std.async.Scope? the scope that cancelled it; nil for [`Task:cancel`]
local Cancelled = {}
Cancelled.__index = Cancelled

---Converts a cancellation to text: `cancelled:` and its reason.
---
---# Examples
---
---```lua
---local task = async.spawn(function() async.sleep(1) end)
---task:cancel("stop")
---local ok, err = pcall(task.wait, task)
---tostring(err) --> "cancelled: stop"
---```
Cancelled.__tostring = function(self) return "cancelled: " .. tostring(self.reason) end

local function cancelled_error(reason, scope)
  return setmetatable({ code = "cancelled", reason = reason or "cancelled", scope = scope }, Cancelled)
end

---Returns `true` if `err` is a cancellation.
---
---Code that catches errors raises a cancellation again, so that its task can end.
---
---# Examples
---
---```lua
---local task = async.spawn(function() async.sleep(1) end)
---task:cancel("stop")
---local ok, err = pcall(task.wait, task)
---async.is_cancelled(err) --> true
---async.is_cancelled("boom") --> false
---```
---@param err any the error to check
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

---A task: a coroutine that the scheduler runs.
---
---[`spawn`], [`group`] and [`thread`] start tasks.
---@class std.async.Task
---@field name string the name: `opts.name`, or `task` and a number
---@field status "ready"|"waiting"|"running"|"done" what the scheduler knows of the task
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
  -- A task the host stopped (a sandbox's limit, a thread's cancellation) did not fail by itself.
  local host_stop = debug.getregistry()["luna.cancel"]
  if not ok and not observed and not async.is_cancelled(value) and (host_stop == nil or value ~= host_stop) then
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

---The options of [`spawn`], when a table comes before the function.
---@class std.async.SpawnOptions
---@field name? string the name of the task, in messages and in [`tasks`] (default `task` and a number)
---@field detached? boolean whether the task starts outside the scopes of its caller (default `false`)

---Starts `fn` as a task, and returns the task before it runs.
---
---`fn` gets the arguments after it. A table before `fn` holds the options: `name` names the task, and
---`detached` starts it outside the scopes of the caller, for work that outlives the call (a server's
---handshakes, which the module stops itself). The task belongs to the caller's scopes, so a [`timeout`]
---or a scope's `cancel` around the caller reaches it. An error that nobody waits for is reported on stderr.
---
---# Examples
---
---```lua
---local task = async.spawn(function(a, b) return a + b end, 2, 3)
---task:wait() --> 5
---```
---
---With a name, the task is listed by [`tasks`] until it ends:
---
---```lua
---local task = async.spawn({name = "adder"}, function() return 2 + 3 end)
---async.tasks()[1].name --> "adder"
---task:wait() --> 5
---```
---
---# Raises
---
---Raises if `fn` is not a function.
---@param fn function|std.async.SpawnOptions the function, or the options then the function
---@param ... any the arguments of `fn`
---@return std.async.Task task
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

---Waits for the task to end, and returns what it returned.
---
---If the task failed, its error is raised here.
---
---# Examples
---
---```lua
---local task = async.spawn(function() return "result" end)
---task:wait() --> "result"
---```
---
---A task's error is raised by its `wait`:
---
---```lua
---local task = async.spawn(function() error("failed", 0) end)
---local ok, err = pcall(task.wait, task)
---ok --> false
---err --> "failed"
---```
---
---# Notes
---
---- Waits in a task by yielding; the other tasks run meanwhile.
---@return any ... what the task returned
function Task:wait()
  if self.status ~= "done" then
    suspend(function(wait) return enqueue(self.waiters, wait) end, "task " .. self.name)
  end
  if self.error ~= nil then
    error(self.error, 0)
  end
  return unpack(self.results, 1, self.results.n)
end

---Cancels the task: it gets a cancellation error at its current wait, or at its next one.
---
---A task that has not started gets it at its first wait. A task in a [`shield`] gets it when the shield
---ends.
---
---# Examples
---
---```lua
---local task = async.spawn(function() async.sleep(1) end)
---task:cancel("stop")
---local ok, err = pcall(task.wait, task)
---ok --> false
---async.is_cancelled(err) --> true
---```
---@param reason? string why it is cancelled, for the error
function Task:cancel(reason)
  cancel_task(self, cancelled_error(reason))
end

---Returns `true` if the task has ended.
---
---# Examples
---
---```lua
---local task = async.spawn(function() return 1 end)
---task:done() --> false
---task:wait()
---task:done() --> true
---```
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
  -- A host that limits the call this code runs in (@std.sandbox) bounds how long a wait may last, and
  -- stops the call from here when its limits say so.
  local bound = yield_state.bound
  if bound then
    local longest = bound()
    if longest and (not timeout or timeout < 0 or longest < timeout) then timeout = longest end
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

---Waits `seconds`; the other tasks run meanwhile.
---
---`async.sleep(0)` lets the others run once. When this module is loaded, [`@std.time`]'s `sleep` waits
---through the scheduler too.
---
---# Examples
---
---```lua
---local started = async.now()
---async.sleep(0.01)
---async.now() - started >= 0.01 --> true
---```
---
---# Raises
---
---Raises if `seconds` is not a number from 0 up.
---
---# Notes
---
---- A cancellation ends the wait with its error.
---@param seconds number the time to wait; 0 lets the others run once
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

---Waits until one of the descriptors is ready, and returns it with its mode.
---
---`list` holds pairs: a descriptor, then `"r"` to wait until it can be read or `"w"` until it can be
---written. Each descriptor can be awaited by one task at a time. Modules that do I/O use it, such as
---[`@std.process`] and [`@std.net`].
---
---# Examples
---
---```lua no-run
---# local sock ---@type integer
---# local pipe ---@type integer
---local fd, mode = async.ready({sock, "r", pipe, "w"}, 5)
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `timeout`: no descriptor was ready in `timeout` seconds.
---- `permission`: a descriptor cannot be watched, such as a regular file.
---@param list (integer|string)[] pairs of a descriptor and `"r"` or `"w"`
---@param timeout? number seconds to wait; waits without a limit when nil
---@return integer|nil fd the ready descriptor
---@return string mode_or_message `"r"` or `"w"`, or the message of an error
---@return string? code `"timeout"` or the poller's refusal
function async.ready(list, timeout)
  return wait_fds(list, timeout, "ready")
end

---Waits until the descriptor can be read, or is closed: returns `true`.
---
---A descriptor of a socket or a pipe. Each descriptor can be awaited by one task at a time.
---
---# Examples
---
---```lua no-run
---# local fd ---@type integer
---assert(async.readable(fd, 5))
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `timeout`: the descriptor was not readable in `timeout` seconds.
---- `permission`: the descriptor cannot be watched, such as a regular file.
---@param fd integer the descriptor
---@param timeout? number seconds to wait; waits without a limit when nil
---@return true|nil ready `true` when the descriptor can be read
---@return string? message why it is not
---@return string? code `"timeout"` or the poller's refusal
function async.readable(fd, timeout)
  local ready, message, code = wait_fds({ fd, "r" }, timeout, "readable")
  if ready == nil then return nil, message, code end
  return true
end

---Waits until the descriptor can be written: returns `true`.
---
---A descriptor of a socket or a pipe. Each descriptor can be awaited by one task at a time.
---
---# Examples
---
---```lua no-run
---# local fd ---@type integer
---assert(async.writable(fd, 5))
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `timeout`: the descriptor was not writable in `timeout` seconds.
---- `permission`: the descriptor cannot be watched, such as a regular file.
---@param fd integer the descriptor
---@param timeout? number seconds to wait; waits without a limit when nil
---@return true|nil ready `true` when the descriptor can be written
---@return string? message why it is not
---@return string? code `"timeout"` or the poller's refusal
function async.writable(fd, timeout)
  local ready, message, code = wait_fds({ fd, "w" }, timeout, "writable")
  if ready == nil then return nil, message, code end
  return true
end

-- Scopes, timeouts, shields ------------------------------------------------------

---A scope: cancelling it cancels the work that runs in it. See [`scope`].
---@class std.async.Scope
---@field package members table<table, true>
---@field cancelled boolean whether [`cancel`] has been called
---@field error std.async.cancelled? the cancellation that the scope's work gets
local Scope = {}
Scope.__index = Scope

local function new_scope()
  return setmetatable({ members = {}, cancelled = false }, Scope)
end

---Cancels the work that runs in the scope, and the tasks started in it.
---
---Each of them gets a cancellation error at its current or next wait. A second call does nothing.
---
---# Examples
---
---```lua
---local scope = async.scope()
---scope:cancel("stop")
---scope:cancel("again") -- does nothing
---scope.cancelled --> true
---```
---@param reason? string why, for the error message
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

---Runs `fn(...)` in the scope; returns its results.
---
---Other errors are raised.
---
---# Examples
---
---```lua
---local scope = async.scope()
---scope:run(function(a, b) return a + b end, 2, 3) --> 5
---```
---
---# Errors
---
---Returns `nil, message, code` when the scope is cancelled while `fn` runs:
---
---- `cancelled`: the scope was cancelled.
---@param fn function
---@param ... any the arguments of `fn`
---@return any ... what `fn` returns
function Scope:run(fn, ...)
  local r = run_in_scope(self, fn, ...)
  if r[1] then return unpack(r, 2, r.n) end
  if async.is_cancelled(r[2]) and r[2].scope == self then
    return nil, "async: cancelled: " .. tostring(r[2].reason), "cancelled"
  end
  error(r[2], 0)
end

---Returns a scope: work run in it is cancelled when the scope is cancelled.
---
---A scope lets a task other than the one that runs the work stop it, as [`timeout`] does for its own call.
---
---# Examples
---
---```lua
---local scope = async.scope()
---local task = async.spawn(function() return scope:run(async.sleep, 1) end)
---scope:cancel("stop")
---local result, message, code = task:wait()
---code --> "cancelled"
---```
---@return std.async.Scope scope
function async.scope()
  return new_scope()
end

---Runs `fn(...)` for at most `seconds`.
---
---It returns the results of `fn`, or `nil, message, "timeout"` when the time passes first.
---
---When the time is up, everything in `fn` is cancelled: at any depth, and in the tasks it started. An
---error of `fn` is raised.
---
---# Examples
---
---```lua
---async.timeout(1, function(a, b) return a + b end, 2, 3) --> 5
---```
---
---When the time passes, the call returns the error convention:
---
---```lua
---local result, message, code = async.timeout(0.01, function() async.sleep(1) end)
---code --> "timeout"
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `timeout`: `seconds` passed before `fn` returned.
---
---# Raises
---
---Raises if `seconds` is not a number from 0 up.
---@param seconds number the time allowed, in seconds
---@param fn function
---@param ... any the arguments of `fn`
---@return any ... what `fn` returns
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

---Like [`timeout`], with the time to stop at instead of a number of seconds.
---
---`at` is on the clock of [`now`]. A time that has passed stops `fn` at once.
---
---# Examples
---
---```lua
---async.deadline(async.now() + 1, function() return "in time" end) --> "in time"
---```
---
---A time that has passed gives the timeout error:
---
---```lua
---local result, message, code = async.deadline(async.now() - 1, function() async.sleep(0) end)
---code --> "timeout"
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `timeout`: `at` passed before `fn` returned.
---
---# Raises
---
---Raises if `at` is not a number.
---@param at number the time to stop at, on the clock of [`now`]
---@param fn function
---@param ... any the arguments of `fn`
---@return any ... what `fn` returns
function async.deadline(at, fn, ...)
  if type(at) ~= "number" or at ~= at then
    error(("bad argument #1 to 'deadline' (a time expected, got %s)"):format(tostring(at)), 2)
  end
  return async.timeout(math.max(at - now(), 0), fn, ...)
end

---Runs `fn(...)` where a cancellation waits until it returns.
---
---A cancellation that arrives meanwhile is delivered at the first wait after `fn` returns. Use it for
---clean-up that must finish, such as closing a connection. An error of `fn` is raised afterwards.
---
---# Examples
---
---```lua
---local done = {}
---local task = async.spawn(function()
---  async.shield(function() async.sleep(0.01) done[1] = "cleaned" end)
---  async.sleep(1) -- the cancellation arrives here
---end)
---task:cancel("stop")
---pcall(task.wait, task)
---done[1] --> "cleaned"
---```
---@param fn function
---@param ... any the arguments of `fn`
---@return any ... what `fn` returns
function async.shield(fn, ...)
  local task = current
  task.shield = task.shield + 1
  local r = pack(pcall(fn, ...))
  task.shield = task.shield - 1
  if not r[1] then error(r[2], 0) end
  return unpack(r, 2, r.n)
end

---Returns the monotonic clock in seconds; a difference of two readings is a duration.
---
---# Examples
---
---```lua
---local started = async.now()
---async.now() >= started --> true
---```
---@return number seconds
function async.now()
  return now()
end

-- Groups ------------------------------------------------------------------------

---A group of tasks that all end before the call of [`group`] returns.
---@class std.async.Group
---@field package slot_waiters table[]
---@field package waiter table?
---@field package tasks std.async.Task[]
---@field package scope std.async.Scope
---@field package ended boolean?
---@field max? integer the most tasks that run at once, set by [`limit`]
---@field running integer the tasks that have not ended
---@field error any the first error of a task, which [`group`] raises
local Group = {}
Group.__index = Group

---Starts `fn(...)` as a task of the group, and returns the task.
---
---With a limit ([`limit`]) and no free place, it waits for one.
---
---# Examples
---
---```lua
---local results = async.group(function(g)
---  g:spawn(function() return "one" end)
---end)
---results[1] --> "one"
---```
---
---# Raises
---
---Raises if `fn` is not a function, or if the group has ended.
---@param fn function
---@param ... any the arguments of `fn`
---@return std.async.Task task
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

---Allows at most `n` tasks of the group to run at once.
---
---# Examples
---
---```lua
---local running, most = 0, 0
---async.group(function(g)
---  g:limit(2)
---  for _ = 1, 4 do
---    g:spawn(function()
---      running = running + 1
---      most = math.max(most, running)
---      async.sleep(0) -- the others run meanwhile
---      running = running - 1
---    end)
---  end
---end)
---most --> 2
---```
---@param n integer the most tasks at once; at least 1
function Group:limit(n)
  self.max = n
end

---@package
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

---Runs `fn(g)`, where `g:spawn(...)` starts tasks, and waits for all of them.
---
---If one task fails, the others are cancelled, and its error is raised once they have ended. The
---results are the first result of each task, in the order that they were started.
---
---# Examples
---
---```lua
---local results = async.group(function(g)
---  g:spawn(function() async.sleep(0.01) return "a" end)
---  g:spawn(function() return "b" end)
---end)
---results[1] --> "a"
---results[2] --> "b"
---```
---
---A failing task raises its error once the others are cancelled:
---
---```lua
---local ok, err = pcall(async.group, function(g)
---  g:spawn(function() error("disk full", 0) end)
---  g:spawn(function() async.sleep(1) end)
---end)
---ok --> false
---err --> "disk full"
---```
---
---# Notes
---
---- A cancellation of the caller cancels the tasks, and the call waits for them to end.
---@param fn fun(g: std.async.Group)
---@return any[] results the first result of each task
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

---Runs the functions concurrently, and returns the first result of each, in order.
---
---The first error cancels the others and is raised.
---
---# Examples
---
---```lua
---local a, b = async.all(function() async.sleep(0.01) return 1 end, function() return 2 end)
---a --> 1
---b --> 2
---```
---@param ... function the functions to run
---@return any ... the first result of each function, in order
function async.all(...)
  local fns = pack(...)
  local results = async.group(function(g)
    for i = 1, fns.n do g:spawn(fns[i]) end
  end)
  return unpack(results, 1, fns.n)
end

---Runs the functions concurrently, and returns the result of the first one to end.
---
---The others are cancelled. An error of the first one to end is raised.
---
---# Examples
---
---```lua
---async.race(function() async.sleep(1) return "slow" end, function() return "fast" end) --> "fast"
---```
---
---# Raises
---
---Raises if no function is given.
---@param ... function the functions to race
---@return any ... the results of the first one to end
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

---Runs the functions concurrently, and returns the outcome of each once all have ended.
---
---An outcome is `{ok = true, value = …}` or `{ok = false, error = …}`. No error is raised.
---
---# Examples
---
---```lua
---local outcomes = async.settle(function() return 1 end, function() error("boom", 0) end)
---outcomes[1].value --> 1
---outcomes[2].ok --> false
---outcomes[2].error --> "boom"
---```
---@param ... function the functions to run
---@return {ok: boolean, value: any, error: any}[] outcomes one per function, in order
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

---A channel between tasks: the values sent are received in order. See [`channel`].
---@class std.async.Channel
---@field capacity integer the most values the buffer holds; 0 for none
---@field closed boolean whether [`close`] has been called
---@field package buffer table
---@field package head integer
---@field package tail integer
---@field package receivers table[]
---@field package senders table[]
local Channel = {}
Channel.__index = Channel

---Returns a channel, which tasks use to pass values to each other.
---
---With a capacity, sends go on until the buffer is full, then wait. Without one (0), a send waits for its
---receiver. Values cannot be `nil`.
---
---# Examples
---
---```lua
---local jobs = async.channel(3)
---jobs:send("a") --> true
---jobs:send("b") --> true
---jobs:receive() --> "a"
---jobs:close()
---jobs:receive() --> "b"
---local job, message, code = jobs:receive()
---code --> "closed"
---```
---
---Without a capacity, a send waits for its receiver:
---
---```lua
---local ch = async.channel()
---async.spawn(function() ch:send("hello") end)
---ch:receive() --> "hello"
---```
---
---# Raises
---
---Raises if `capacity` is not a whole number from 0 up.
---@param capacity? integer the buffer's size; 0 when nil
---@return std.async.Channel channel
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

---Sends a value, waiting for room or for a receiver; returns `true`.
---
---A send that waits ends with `nil, message, "closed"` if the channel closes first.
---
---# Examples
---
---```lua
---local ch = async.channel(1)
---ch:send("first") --> true
---ch:close()
---ch:send("late") --> nil
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the channel is closed.
---
---# Raises
---
---Raises if `value` is nil.
---@param value any not nil
---@return true|nil sent `true` when the value was sent
---@return string? message why it was not sent
---@return string? code `"closed"`
function Channel:send(value)
  check_value(value, "send")
  local ok, message, code = offer(self, value)
  if code ~= "full" then return ok, message, code end
  return suspend(function(wait) return enqueue(self.senders, wait, { value = value }) end, "send on a channel")
end

---Receives a value, waiting for one; returns the value.
---
---# Examples
---
---```lua
---local ch = async.channel()
---async.spawn(function() ch:send("hello") end)
---ch:receive() --> "hello"
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the channel is closed and empty.
---
---# Notes
---
---- Waits for a value; the other tasks run meanwhile.
---@return any value
---@return string? message
---@return string? code `"closed"`
function Channel:receive()
  local value, message, code = take(self)
  if code ~= "empty" then return value, message, code end
  return suspend(function(wait) return enqueue(self.receivers, wait) end, "receive on a channel")
end

---Sends a value if there is room or a receiver, without waiting.
---
---# Examples
---
---```lua
---local ch = async.channel(1)
---ch:try_send("a") --> true
---local sent, message, code = ch:try_send("b")
---code --> "full"
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `full`: the buffer is full, and no task waits to receive.
---- `closed`: the channel is closed.
---
---# Raises
---
---Raises if `value` is nil.
---@param value any not nil
---@return true|nil sent `true` when the value was sent
---@return string? message why it was not sent
---@return string? code `"full"` or `"closed"`
function Channel:try_send(value)
  check_value(value, "try_send")
  return offer(self, value)
end

---Receives a value if one is ready, without waiting.
---
---# Examples
---
---```lua
---local ch = async.channel(1)
---local value, message, code = ch:try_receive()
---code --> "empty"
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `empty`: no value is ready.
---- `closed`: the channel is closed and empty.
---@return any value
---@return string? message
---@return string? code `"empty"` or `"closed"`
function Channel:try_receive()
  return take(self)
end

---Closes the channel: nothing more can be sent, and buffered values can still be received.
---
---Receivers get what is buffered, then `nil, message, "closed"`. Tasks waiting to send get the same.
---Closing twice does nothing.
---
---# Examples
---
---```lua
---local ch = async.channel(1)
---ch:send("last") --> true
---ch:close()
---ch:receive() --> "last"
---ch:receive() --> nil
---```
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

---Returns an iterator over the values, until the channel is closed.
---
---In a task, call the iterator by hand: Lua 5.1 cannot wait inside a `for` iterator. In the main code, a
---`for` loop works.
---
---# Examples
---
---```lua
---local jobs = async.channel(2)
---jobs:send("a")
---jobs:send("b")
---jobs:close()
---local seen = {}
---for job in jobs:items() do seen[#seen + 1] = job end
---seen --> {"a", "b"}
---```
---@return fun(): any next the next value, or nil when the channel is closed
function Channel:items()
  return function()
    return (self:receive())
  end
end

---Waits for the first case that is ready, and returns its index and its result.
---
---A case is `{ch, "receive"}`, `{ch, "send", value}` or `{timeout = seconds}`. Cases that are ready at
---once are taken in order. A timeout returns only its index.
---
---# Examples
---
---```lua
---local a, b = async.channel(1), async.channel(1)
---b:send("from b")
---local index, value = async.select({{a, "receive"}, {b, "receive"}})
---index --> 2
---value --> "from b"
---```
---
---A timeout is a case too:
---
---```lua
---local ch = async.channel()
---async.select({{ch, "receive"}, {timeout = 0.01}}) --> 2
---```
---
---# Raises
---
---Raises if a case is not one of those forms.
---@param cases table[] the cases, in order of preference
---@return integer index the case that was ready (the timeout's index for a timeout)
---@return any ... the case's result: the value, or `true` for a send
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

---A semaphore: a number of places that tasks take and give back.
---@class std.async.Semaphore
---@field package available integer
---@field package size integer
---@field package waiters table[]
local Semaphore = {}
Semaphore.__index = Semaphore

---Returns a semaphore of `n` places: at most `n` tasks hold one at a time.
---
---# Examples
---
---```lua
---local sem = async.semaphore(2)
---sem:try_acquire() --> true
---sem:try_acquire() --> true
---sem:try_acquire() --> false
---sem:release()
---```
---
---# Raises
---
---Raises if `n` is not a whole number from 1 up.
---@param n integer the places; at least 1
---@return std.async.Semaphore semaphore
function async.semaphore(n)
  if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then
    error(("bad argument #1 to 'semaphore' (a positive integer expected, got %s)"):format(tostring(n)), 2)
  end
  return setmetatable({ available = n, size = n, waiters = {} }, Semaphore)
end

---Takes a place, waiting for one if none is free.
---
---# Examples
---
---```lua
---local sem = async.semaphore(1)
---sem:acquire()
---sem:try_acquire() --> false
---sem:release()
---```
function Semaphore:acquire()
  if self.available > 0 then
    self.available = self.available - 1
    return
  end
  suspend(function(wait) return enqueue(self.waiters, wait) end, "a semaphore")
end

---Takes a place if one is free; returns `true` if it did.
---
---# Examples
---
---```lua
---local sem = async.semaphore(1)
---sem:try_acquire() --> true
---sem:try_acquire() --> false
---```
---@return boolean taken
function Semaphore:try_acquire()
  if self.available > 0 then
    self.available = self.available - 1
    return true
  end
  return false
end

---Gives a place back, to the first task that waits for one.
---
---# Examples
---
---```lua
---local sem = async.semaphore(1)
---sem:acquire()
---sem:release()
---sem:try_acquire() --> true
---```
---
---# Raises
---
---Raises if more places are given back than were taken.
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

---Runs `fn(...)` holding a place, and gives the place back even when `fn` raises.
---
---# Examples
---
---```lua
---local sem = async.semaphore(1)
---sem:with(function() return "work" end) --> "work"
---sem:try_acquire() --> true
---```
---@param fn function
---@param ... any the arguments of `fn`
---@return any ... what `fn` returns
function Semaphore:with(fn, ...)
  return with(self, fn, ...)
end

---An event that tasks wait for, until it is set.
---@class std.async.Event
---@field package flag boolean
---@field package waiters table[]
local Event = {}
Event.__index = Event

---Returns an event, which tasks wait for until it is set.
---
---# Examples
---
---```lua
---local ready = async.event()
---local task = async.spawn(function() ready:wait() return "go" end)
---ready:set()
---task:wait() --> "go"
---```
---@return std.async.Event event
function async.event()
  return setmetatable({ flag = false, waiters = {} }, Event)
end

---Sets the event: the tasks waiting for it go on, and later waits return at once.
---
---# Examples
---
---```lua
---local event = async.event()
---event:set()
---event:is_set() --> true
---event:wait() -- returns at once
---```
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
---
---# Examples
---
---```lua
---local event = async.event()
---event:set()
---event:clear()
---event:is_set() --> false
---```
function Event:clear()
  self.flag = false
end

---Returns `true` if the event is set.
---
---# Examples
---
---```lua
---local event = async.event()
---event:is_set() --> false
---event:set()
---event:is_set() --> true
---```
---@return boolean
function Event:is_set()
  return self.flag
end

---Waits until the event is set.
---
---# Examples
---
---```lua
---local event = async.event()
---async.spawn(function() async.sleep(0.01) event:set() end)
---event:wait()
---event:is_set() --> true
---```
function Event:wait()
  if self.flag then return end
  suspend(function(wait) return enqueue(self.waiters, wait) end, "an event")
end

---A mutex for a section that waits inside: one task at a time holds it.
---@class std.async.Mutex
---@field package owner table?
---@field package waiters table[]
---@field acquire function the same as [`lock`]
---@field release function the same as [`unlock`]
local Mutex = {}
Mutex.__index = Mutex

---Returns a mutex, for a section that waits in the middle of its code.
---
---Between two waits, tasks never interleave, so code that does not wait needs no mutex. A mutex is not
---reentrant: a task that holds it and takes it again raises an error.
---
---# Examples
---
---```lua
---local mutex = async.mutex()
---mutex:with(function() return "done" end) --> "done"
---```
---@return std.async.Mutex mutex
function async.mutex()
  return setmetatable({ waiters = {} }, Mutex)
end

---Takes the mutex, waiting for it when another task holds it.
---
---# Examples
---
---```lua
---local mutex = async.mutex()
---mutex:lock()
---mutex:try_lock() --> false
---mutex:unlock()
---```
---
---# Raises
---
---Raises if this task already holds the mutex.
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

---Takes the mutex if it is free; returns `true` if it did.
---
---# Examples
---
---```lua
---local mutex = async.mutex()
---mutex:try_lock() --> true
---mutex:unlock()
---```
---@return boolean taken
function Mutex:try_lock()
  if self.owner ~= nil then return false end
  self.owner = current
  return true
end

---Gives the mutex back, to the first task that waits for it.
---
---# Examples
---
---```lua
---local mutex = async.mutex()
---mutex:lock()
---mutex:unlock()
---mutex:try_lock() --> true
---```
---
---# Raises
---
---Raises if this task does not hold the mutex.
function Mutex:unlock()
  if self.owner ~= current then
    error("async: the mutex is not held by this task", 2)
  end
  local entry = dequeue(self.waiters)
  self.owner = entry and entry.wait.task or nil
  if entry then wake(entry) end
end

Mutex.acquire, Mutex.release = Mutex.lock, Mutex.unlock

---Runs `fn(...)` holding the mutex, and gives it back even when `fn` raises.
---
---# Examples
---
---```lua
---local mutex = async.mutex()
---mutex:with(function() return "done" end) --> "done"
---```
---@param fn function
---@param ... any the arguments of `fn`
---@return any ... what `fn` returns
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

---Runs `fn(...)` on a thread of its own, and returns its task.
---
---Use it for work that keeps the CPU busy. Arguments and results are copied: nil, booleans, numbers,
---strings and tables of those (shared tables and cycles kept, metatables dropped). `fn` cannot use the
---locals around it: it requires the modules it needs. Cancelling the task stops the thread's Lua code at
---its next instruction. A table before `fn` holds the options: `name` names the task.
---
---# Examples
---
---```lua
---local total = async.thread(function(n)
---  local sum = 0
---  for i = 1, n do sum = sum + i end
---  return sum
---end, 100):wait()
---total --> 5050
---```
---
---A local of the code around `fn` is an error, since the function travels as bytecode:
---
---```lua
---local factor = 2
---local ok, err = pcall(async.thread, function(n) return n * factor end, 1)
---ok --> false
---err:find("factor", 1, true) ~= nil --> true
---```
---
---# Errors
---
---Returns `nil, message, code` when the thread cannot start:
---
---- `memory`: the thread's Lua state could not be made.
---- `limit`: the process has no descriptor left for the thread.
---- `io`: the system could not start a thread.
---
---# Raises
---
---Raises if `fn` is not a Lua function, if it uses a local of the code around it, or if an argument
---cannot be copied.
---@param fn function|std.async.SpawnOptions the function, or the options then the function
---@param ... any the arguments, copied to the thread
---@return std.async.Task|nil task
---@return string? message why the thread did not start
---@return string? code why it did not start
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

---A pool of threads: at most `size` of its threads run at once. See [`threads`].
---@class std.async.Pool
---@field package size integer
---@field package slots std.async.Semaphore
---@field package running integer
---@field package most integer
local Pool = {}
Pool.__index = Pool

---The options of [`threads`].
---@class std.async.PoolOptions
---@field size integer the most threads that run at once; at least 1

---Returns a pool of threads: at most `opts.size` of its tasks run at once.
---
---# Examples
---
---```lua
---local pool = async.threads({size = 2})
---pool:peak() --> 0
---```
---
---# Raises
---
---Raises if `size` is not a whole number from 1 up.
---@param opts std.async.PoolOptions
---@return std.async.Pool pool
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

---Runs `fn(...)` on one of the pool's threads, when one is free, and returns its task.
---
---The arguments are copied as in [`thread`]. The task waits for a free thread first.
---
---# Examples
---
---```lua
---local pool = async.threads({size = 2})
---local task = pool:run(function(n) return n * 2 end, 21)
---task:wait() --> 42
---pool:peak() --> 1
---```
---@param fn function the function to run on the thread
---@param ... any the arguments, copied to the thread
---@return std.async.Task task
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

---Returns the most threads that have run at once.
---
---# Examples
---
---```lua
---local pool = async.threads({size = 3})
---pool:peak() --> 0
---```
---@return integer most
function Pool:peak()
  return self.most
end

-- Looking at the tasks ------------------------------------------------------------

---Returns the tasks that have not ended, with their names, statuses and waits.
---
---# Examples
---
---```lua
---local task = async.spawn({name = "adder"}, function() return 2 + 3 end)
---async.tasks()[1].name --> "adder"
---task:wait()
---```
---@return {name: string, status: string, waiting_for: string?}[] tasks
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

---Waits for a signal, and returns its name.
---
---Every task that waits for the signal wakes. A signal that arrives while no task waits is kept for the
---next wait. From the first wait on, the signal no longer ends the program.
---
---# Examples
---
---```lua
---local signal = require("@std.signal")
---local task = async.spawn(function() return async.signal("USR1") end)
---async.sleep(0) -- the task starts waiting
---signal.raise("USR1")
---task:wait() --> "USR1"
---# signal.default("USR1")
---```
---
---# Raises
---
---Raises if `name` is not a string, or if it is called in an `async.thread`.
---@param name string the signal's name, such as `"TERM"`, with or without `SIG`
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

---Returns each task with what it waits for, and its traceback.
---
---SIGQUIT (Ctrl-\) prints this on stderr, and the program goes on.
---
---# Examples
---
---```lua
---local task = async.spawn({name = "adder"}, function() async.sleep(0.01) end)
---async.dump():find('task "adder"', 1, true) ~= nil --> true
---task:wait()
---```
---@return string dump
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

-- For @std code only (@std.net on Windows, where a socket cannot be shut down to wake its waiter): the descriptor
-- was closed, so the tasks that wait on it are woken with a "closed" answer on the next turn and the number is free
-- for a new socket at once (a closed handle's number is reused, and a new wait on it is "already awaited").
---@package
function async._forget(fd)
  for _, waits in ipairs({ readers, writers }) do
    local wait = waits[fd]
    if wait then
      waits[fd] = nil
      add_timer(now(), wait, nil, "async: the descriptor was closed", "closed")
    end
  end
  update_poller(fd)
end

-- For @std code only: the main code's task (what `_current` gives outside
-- any task).
---@package
function async._main()
  return main_task
end

---The policy of [`on_exit`]: what happens to the tasks still alive at the end.
---@class std.async.ExitPolicy
---@field action? "cancel"|"wait"|"kill" what happens to the tasks (default `"cancel"`)
---@field grace? number seconds that cancelled tasks have to end (default `5`)
---@field warn? boolean whether to warn on stderr about the tasks (default `true`)

---Sets what happens to the tasks that are still alive when the main code ends.
---
---The action is `"cancel"` by default: the tasks are cancelled, have `grace` seconds to end, and a
---warning names them. `"wait"` makes the program wait for them, and `"kill"` ends them at once. A
---function gets the tasks and returns the action.
---
---# Examples
---
---```lua
---async.on_exit({action = "wait", warn = false})
---```
---
---# Raises
---
---Raises if `policy` is not a table or a function, or if its action is not one of the three.
---@param policy std.async.ExitPolicy|fun(tasks: table[]): string the policy, or a function that chooses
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

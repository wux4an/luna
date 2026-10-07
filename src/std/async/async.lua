-- @std.async: tasks, waits and cancellation (docs/specs/std-async.md).
-- Tasks are coroutines; a function that waits has the same signature in a
-- task and out of one: in a task it yields to the scheduler, in the main
-- code it runs the event loop until its own wait is over. Every task
-- belongs to a group or to the program, cancellation and timeouts are
-- scopes, and no failure is lost.
local core = require("@std.async.native")

local yield_state = debug.getregistry()["luna.yield"]
local MARK, raw_resume = yield_state.mark, yield_state.resume
local co_create, co_status, co_yield = coroutine.create, coroutine.status, coroutine.yield
local now = core.now

---@class std.async
local async = {}

local function pack(...) return {n = select("#", ...), ...} end

-- Errors -----------------------------------------------------------------------

-- What a cancelled task gets at its wait: an error value with code
-- "cancelled" (and the scope that cancelled it, for timeouts).
local Cancelled = {}
Cancelled.__index = Cancelled
Cancelled.__tostring = function(self) return "cancelled: " .. tostring(self.reason) end

local function cancelled_error(reason, scope)
    return setmetatable({code = "cancelled", reason = reason or "cancelled", scope = scope}, Cancelled)
end

---Whether an error is a cancellation (do not swallow it: let it reach the
---task's top or its scope).
---@param err any
---@return boolean
function async.is_cancelled(err)
    return getmetatable(err) == Cancelled
end

-- The loop's state -----------------------------------------------------------------

local CANCEL = {}                -- the first value a wait is fired with when its task is cancelled
local poller = assert(core.poller())
-- Tasks to resume, in order: a queue with explicit ends (a table emptied
-- from the front has holes, and # is not defined on it).
local ready, ready_head, ready_tail = {}, 1, 0
local timers = {}                -- a binary heap of {at, wait}
local readers, writers = {}, {}  -- fd -> wait
local watched = {}               -- fd -> what the poller watches ("r", "w", "rw")
local live = {}                  -- task -> true, the tasks not done
local live_count = 0
local next_id = 0

---@class std.async.Task
---@field name string
---@field status "ready"|"waiting"|"running"|"done"
---@field package waiters table[]
---@field package results table?
---@field package error any
local Task = {}
Task.__index = Task

-- The main code: a task without a coroutine (it pumps the loop to wait).
local main_task = setmetatable({name = "main", status = "running", scopes = {}, shield = 0}, Task)
local current = main_task

local function heap_push(entry)
    timers[#timers + 1] = entry
    local i = #timers
    while i > 1 do
        local parent = math.floor(i / 2)
        if timers[parent].at <= timers[i].at then break end
        timers[parent], timers[i] = timers[i], timers[parent]
        i = parent
    end
end

local function heap_pop()
    local top = timers[1]
    local last = table.remove(timers)
    if #timers > 0 then
        timers[1] = last
        local i = 1
        while true do
            local smallest, l, r = i, i * 2, i * 2 + 1
            if timers[l] and timers[l].at < timers[smallest].at then smallest = l end
            if timers[r] and timers[r].at < timers[smallest].at then smallest = r end
            if smallest == i then break end
            timers[smallest], timers[i] = timers[i], timers[smallest]
            i = smallest
        end
    end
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
    local entry = {at = at, wait = wait, values = pack(...)}
    heap_push(entry)
    return function() entry.dead = true end
end

-- A timer that calls fn at `at` (a timeout cancelling its scope).
local function add_callback(at, fn)
    local entry = {at = at, fn = fn}
    heap_push(entry)
    return function() entry.dead = true end
end

local function update_poller(fd)
    local want = (readers[fd] and "r" or "") .. (writers[fd] and "w" or "")
    local had = watched[fd]
    if want == (had or "") then return end
    assert(poller:set(fd, want:find("r") ~= nil, want:find("w") ~= nil, had ~= nil))
    watched[fd] = want ~= "" and want or nil
end

-- Waits ---------------------------------------------------------------------------

local pump

-- The current task waits: `register(wait)` installs what will fire it and
-- returns a clean-up. Returns the values it is fired with; a cancellation
-- is raised here (never between two waits).
local function suspend(register, what)
    local task = current
    if task.cancel_pending and task.shield == 0 then
        local err = task.cancel_pending
        task.cancel_pending = nil
        error(err, 0)
    end
    local wait = {task = task, what = what}
    wait.cleanup = register(wait)
    task.waiting = wait
    task.status = "waiting"
    local results
    if task.co then
        results = pack(co_yield(MARK, wait))
    else
        results = pack(pump(wait))
    end
    task.status = "running"
    if results[1] == CANCEL then
        error(results[2], 0)
    end
    return unpack(results, 1, results.n)
end

-- Cancels a task: at its wait now, or at its next wait (shielded or
-- running).
local function cancel_task(task, err)
    if task.status == "done" then return end
    if task.waiting and task.shield == 0 then
        fire(task.waiting, CANCEL, err)
    else
        task.cancel_pending = task.cancel_pending or err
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
                finish(task, false, r[2], debug.traceback(task.co, tostring(r[2])))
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
    local observed = #task.waiters > 0 or task.group ~= nil
    for _, wait in ipairs(task.waiters) do fire(wait, task) end
    task.waiters = {}
    if task.group then task.group:child_done(task) end
    if not ok and not observed and not async.is_cancelled(value) then
        io.stderr:write(("async: task %q failed: %s\n"):format(task.name, tostring(trace or value)))
    end
end

local function new_task(fn, args, opts)
    next_id = next_id + 1
    local task = setmetatable({
        name = opts.name or ("task " .. next_id), id = next_id, co = co_create(fn), args = args,
        status = "ready", waiters = {}, shield = 0, group = opts.group, scopes = {},
    }, Task)
    -- It belongs to every scope of its parent (cancellation reaches it).
    for _, scope in ipairs(current.scopes) do
        task.scopes[#task.scopes + 1] = scope
        scope.members[task] = true
        if scope.cancelled then task.cancel_pending = scope.error end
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
---
---```lua
---local task = async.spawn(function(url) return http.fetch(url) end, url)
---local res = task:wait()
---```
---@param fn function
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
        suspend(function(wait)
            self.waiters[#self.waiters + 1] = wait
            return nil
        end, "task " .. self.name)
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
                :format(target.what or "something"), 0)
        end
        return
    end
    local fds, events = assert(poller:wait(timeout or -1))
    for i, fd in ipairs(fds) do
        local e = events[i]
        if e:find("r") and readers[fd] then fire(readers[fd], true) end
        if e:find("w") and writers[fd] then fire(writers[fd], true) end
    end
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
    if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 then
        error(("bad argument #1 to 'sleep' (a duration in seconds expected, got %s)"):format(tostring(seconds)), 2)
    end
    suspend(function(wait) return add_timer(now() + seconds, wait) end, ("sleep %gs"):format(seconds))
end

---@return true|nil, string?, string?
local function wait_fd(table_, fd, timeout, func)
    if type(fd) ~= "number" then
        error(("bad argument #1 to '%s' (a descriptor expected, got %s)"):format(func, type(fd)), 3)
    end
    if table_[fd] then
        error(("async.%s: descriptor %d is already awaited by another task"):format(func, fd), 3)
    end
    return suspend(function(wait)
        table_[fd] = wait
        update_poller(fd)
        local cancel_timer
        if timeout then
            cancel_timer = add_timer(now() + timeout, wait, nil, ("async.%s: timeout"):format(func), "timeout")
        end
        return function()
            if table_[fd] == wait then
                table_[fd] = nil
                update_poller(fd)
            end
            if cancel_timer then cancel_timer() end
        end
    end, ("%s %d"):format(func, fd))
end

---Waits until the descriptor can be read (or is closed): `true`, or `nil,
---message, "timeout"`. For modules that do I/O (@std.net, @std.process).
---@param fd integer
---@param timeout? number seconds
---@return true|nil ready
---@return string? message
---@return string? code
function async.readable(fd, timeout)
    return wait_fd(readers, fd, timeout, "readable")
end

---Waits until the descriptor can be written: `true`, or `nil, message,
---"timeout"`.
---@param fd integer
---@param timeout? number
---@return true|nil ready
---@return string? message
---@return string? code
function async.writable(fd, timeout)
    return wait_fd(writers, fd, timeout, "writable")
end

-- Scopes, timeouts, shields ------------------------------------------------------

---@class std.async.Scope
---@field package members table<table, true>
local Scope = {}
Scope.__index = Scope

local function new_scope()
    return setmetatable({members = {}, cancelled = false}, Scope)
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
    if scope.cancelled then task.cancel_pending = task.cancel_pending or scope.error end
    local r = pack(pcall(fn, ...))
    scope.members[task] = nil
    for i = #task.scopes, 1, -1 do
        if task.scopes[i] == scope then table.remove(task.scopes, i) break end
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
---local user, err, code = async.timeout(5, fetch_user, 1)
---```
---@param seconds number
---@param fn function
---@param ... any
---@return any ...
function async.timeout(seconds, fn, ...)
    if type(seconds) ~= "number" or seconds < 0 then
        error("bad argument #1 to 'timeout' (seconds expected)", 2)
    end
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
    while self.max and self.running >= self.max do
        suspend(function(wait)
            self.slot_waiters[#self.slot_waiters + 1] = wait
            return nil
        end, "a free place in the group")
    end
    self.running = self.running + 1
    local task = new_task(fn, pack(...), {group = self, scope = self.scope})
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
        end
    end
    local slot = table.remove(self.slot_waiters, 1)
    if slot then fire(slot) end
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
---local users = async.group(function(g)
---    for _, id in ipairs(ids) do g:spawn(fetch_user, id) end
---end)
---```
---@param fn fun(g: std.async.Group)
---@return any[] results
function async.group(fn)
    local group = setmetatable({tasks = {}, running = 0, slot_waiters = {}, scope = new_scope()}, Group)
    local r = run_in_scope(group.scope, fn, group)
    if not r[1] and group.error == nil then
        group.error = r[2]
        group.scope:cancel("the group's function failed")
    end
    -- Wait for every task, also when this task is cancelled meanwhile.
    local ok, err = pcall(wait_group, group)
    if not ok then
        group.scope:cancel(async.is_cancelled(err) and err.reason or "cancelled")
        async.shield(wait_group, group)
        error(err, 0)
    end
    if group.error ~= nil then error(group.error, 0) end
    local results = {}
    for i, task in ipairs(group.tasks) do results[i] = task.results and task.results[1] end
    return results
end

---Runs the functions concurrently and returns their first results, in
---order; the first error cancels the others and is raised.
---
---```lua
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
                outcomes[i] = ok and {ok = true, value = value} or {ok = false, error = value}
            end)
        end
    end)
    return outcomes
end

-- Looking at the tasks ------------------------------------------------------------

---The tasks not done: `{name, status, waiting_for}`.
---@return {name: string, status: string, waiting_for: string?}[]
function async.tasks()
    local list = {}
    for task in pairs(live) do
        list[#list + 1] = {name = task.name, id = task.id, status = task.status,
                           waiting_for = task.waiting and task.waiting.what or nil}
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    for _, t in ipairs(list) do t.id = nil end
    return list
end

---Every task with what it waits for and its traceback (also on SIGQUIT).
---@return string
function async.dump()
    local lines = {}
    for task in pairs(live) do
        lines[#lines + 1] = ("task %q (%s%s)\n%s"):format(task.name, task.status,
            task.waiting and (", waiting for " .. tostring(task.waiting.what)) or "",
            debug.traceback(task.co, "", 0):gsub("^\n", ""))
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end

-- At the end of the program ---------------------------------------------------------

local exit_policy = {action = "cancel", grace = 5, warn = true}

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
        exit_policy = {fn = policy, grace = 5, warn = true}
        return
    end
    if type(policy) ~= "table" then
        error("bad argument #1 to 'on_exit' (a table or a function expected)", 2)
    end
    local action = policy.action or "cancel"
    if action ~= "cancel" and action ~= "wait" and action ~= "kill" then
        error(("async.on_exit: unknown action %q (cancel, wait, kill)"):format(tostring(action)), 2)
    end
    exit_policy = {action = action, grace = policy.grace or 5, warn = policy.warn ~= false}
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
    if live_count == 0 then return end
    local tasks = async.tasks()
    local action = exit_policy.action
    if exit_policy.fn then action = exit_policy.fn(tasks) or "cancel" end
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
        if not ok then io.stderr:write(tostring(err), "\n") break end
        if not has_watched() and #timers == 0 and ready_head > ready_tail and live_count > 0 then
            break -- nothing can wake them
        end
    end
    if live_count > 0 and exit_policy.warn then
        io.stderr:write(("async: %d task(s) did not end: %s\n"):format(live_count, describe(async.tasks())))
    end
end

return async

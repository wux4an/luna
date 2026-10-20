-- @std.http's workers (docs/specs/std-http.md, "Workers and reloads"): the
-- first process binds the sockets and supervises N processes of the same
-- program, which inherit them (descriptors 3, 4…) and serve. A worker that
-- dies is started again; INT and TERM stop every worker gracefully; the
-- reload signal (HUP) starts new workers and then drains the old ones, so
-- no connection waiting in a queue is lost. Internal.

local async = require("@std.async")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")

local M = {}

-- The command that runs this program again: a binary's own arguments, or
-- `luna run <script> …`.
local function command()
    local exe = assert(env.executable())
    local script = arg and arg[0]
    local cmd = {exe}
    -- A binary started through PATH has a bare name in arg[0].
    local own = script and (fs.realpath(script) or (not script:find("/", 1, true) and process.which(script)
        and fs.realpath(process.which(script) --[[@as string]])))
    if not (own and own == fs.realpath(exe)) then
        cmd[#cmd + 1] = "run"
        cmd[#cmd + 1] = script
    end
    for i = 1, arg and #arg or 0 do cmd[#cmd + 1] = arg[i] end
    return cmd
end

local worker, worker_fds

---This process's worker number, when a supervisor started it, and how
---many sockets it passed. The variables are read once and removed, so a
---program the app starts does not take itself for a worker (review).
function M.worker_id()
    if worker == nil then
        worker = tonumber(os.getenv("LUNA_HTTP_WORKER") or "") or false
        worker_fds = tonumber(os.getenv("LUNA_HTTP_FDS") or "")
        env.unset("LUNA_HTTP_WORKER")
        env.unset("LUNA_HTTP_FDS")
    end
    return worker or nil, worker_fds
end

---Runs the supervisor: `listeners` (bound, plain) are passed to `count`
---workers until INT or TERM. `info` is listen's hook value.
function M.supervise(settings, listeners, count, hooks)
    local fds = {}
    for _, l in ipairs(listeners) do fds[#fds + 1] = l.server:fd() end
    local cmd = command()
    local generation, stopping, done = 0, false, async.event()
    local current = {}
    -- Each worker's task is the only one that waits for its child; the
    -- shutdown waits for the tasks.
    local tasks, gone = 0, async.event()

    -- One worker's place: started again when it dies, until its
    -- generation is retired.
    local function keep(id, gen)
        tasks = tasks + 1
        async.spawn({detached = true}, function()
            local delay = 0
            while not stopping and gen == generation do
                local started = os.time()
                local child = process.spawn(cmd, {files = fds, stdin = "null", stdout = "inherit", stderr = "inherit",
                                                  env = {LUNA_HTTP_WORKER = tostring(id), LUNA_HTTP_FDS = tostring(#fds),
                                                         LISTEN_FDS = false, LISTEN_PID = false}})
                if child then
                    current[child] = gen
                    child:wait()
                    current[child] = nil
                end
                -- A worker that keeps failing at once is not started in a loop.
                delay = (os.time() - started < 2) and math.min(math.max(delay * 2, 0.5), 10) or 0
                if delay > 0 and not stopping then async.sleep(delay) end
            end
            tasks = tasks - 1
            if tasks == 0 then gone:set() end
        end)
    end

    local function start_generation()
        generation = generation + 1
        for id = 1, count do keep(id, generation) end
    end

    local function stop_older(gen)
        for child, g in pairs(current) do
            if g < gen then child:kill("TERM") end
        end
    end

    local function stop_all()
        if stopping then return end
        stopping = true
        for child in pairs(current) do child:kill("TERM") end
        if tasks > 0 then
            async.timeout(settings.shutdown_timeout + 5, function() gone:wait() end)
        end
        if tasks > 0 then
            for child in pairs(current) do child:kill("KILL") end
            async.timeout(5, function() gone:wait() end)
        end
        for _, l in ipairs(listeners) do l.server:close() end
        done:set()
    end

    start_generation()
    settings.stop_workers = function() async.spawn({detached = true}, stop_all) end
    for _, name in ipairs({"INT", "TERM"}) do
        async.spawn({detached = true}, function()
            async.signal(name)
            stop_all()
        end)
    end
    if settings.reload_signal then
        async.spawn({detached = true}, function()
            while not stopping do
                async.signal(settings.reload_signal)
                if stopping then return end
                start_generation()
                async.sleep(0.5)   -- the new workers take the sockets first
                stop_older(generation)
            end
        end)
    end
    hooks()
    done:wait()
    return true
end

return M

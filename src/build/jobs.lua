-- luna jobs in parallel: the compile and link steps of `luna build`. Each
-- job is `luna <args...>` (this executable), started with @std.process.
local internal = require("luna.internal")
local process = require("@std.process")
local time = require("@std.time")

local jobs = {}

-- list: {{args...}, ...}; max: jobs at a time (default: the cores).
-- Output and errors go to luna's own. After a failure no more jobs start;
-- the running ones finish.
-- -> true | nil, index of the failed job, its exit code (or signal name)
function jobs.run(list, max)
    max = max or internal.cpus()
    local self = internal.self_exe()
    local running = {}
    local next_job = 1
    local failed, failed_code
    while (next_job <= #list and not failed) or #running > 0 do
        while not failed and #running < max and next_job <= #list do
            local cmd = {self}
            for _, arg in ipairs(list[next_job]) do
                cmd[#cmd + 1] = arg
            end
            local child, err = process.spawn(cmd, {stdin = "null", stdout = "inherit", stderr = "inherit"})
            if child then
                running[#running + 1] = {child = child, index = next_job}
            else
                io.stderr:write("luna: ", err, "\n")
                failed, failed_code = next_job, -1
            end
            next_job = next_job + 1
        end
        local finished = false
        for i = #running, 1, -1 do
            local job = running[i]
            if not job.child:running() then
                local result = assert(job.child:wait())
                table.remove(running, i)
                finished = true
                if not result.ok and not failed then
                    failed, failed_code = job.index, result.code or result.signal
                end
            end
        end
        if not finished and #running > 0 then
            time.sleep(0.005)
        end
    end
    if failed then
        return nil, failed, failed_code
    end
    return true
end

return jobs

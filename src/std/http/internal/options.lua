-- @std.http's option checks, shared by the client and the server: strict
-- tables (an unknown option raises), sizes ("4MB") and durations. Internal.

local M = {}

---Raises "bad argument to '<func>' (<message>)" at the caller of the
---public function, `level` frames above the one that calls this.
function M.bad(func, message, level)
    error(("bad argument to '%s' (%s)"):format(func, message), (level or 1) + 2)
end

---Checks that `opts` is nil or a table whose keys are all in `allowed`.
---@return table
function M.check(opts, allowed, func, level)
    if opts == nil then return {} end
    if type(opts) ~= "table" then M.bad(func, "options: a table expected", (level or 1) + 1) end
    for key in pairs(opts) do
        if not allowed[key] then M.bad(func, ("unknown option '%s'"):format(tostring(key)), (level or 1) + 1) end
    end
    return opts
end

local UNITS = {b = 1, kb = 1024, mb = 1024 * 1024, gb = 1024 * 1024 * 1024, kib = 1024, mib = 1024 * 1024,
               gib = 1024 * 1024 * 1024}

---A size in bytes: a whole number, or a string with KB, MB or GB (powers of
---1024, as nginx and Fiber read them).
---@return integer
function M.size(value, name, func, level)
    if type(value) == "string" then
        local number, unit = value:match("^%s*(%d+%.?%d*)%s*(%a*)%s*$")
        local factor = number and UNITS[(unit == "" and "b" or unit):lower()]
        if factor then value = math.floor(tonumber(number) * factor) end
    end
    if type(value) ~= "number" or value % 1 ~= 0 or value < 1 then
        M.bad(func, ("%s: a positive size expected (bytes, or \"4MB\"), got %s"):format(name, tostring(value)),
              (level or 1) + 1)
    end
    return value
end

---Seconds: a positive number.
---@return number
function M.seconds(value, name, func, level)
    if type(value) ~= "number" or value <= 0 or value ~= value then
        M.bad(func, ("%s: a positive number of seconds expected, got %s"):format(name, tostring(value)), (level or 1) + 1)
    end
    return value
end

return M

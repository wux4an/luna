-- luna fmt's formatter (docs/specs/luna-fmt.md), run inside LuaLS by
-- luna.cmd.fmt.format: EmmyLuaCodeStyle (`code_format`) with luna's style.
--
-- Its one argument is a request file: `key=value` lines (the style), an
-- empty line, then one `input<TAB>output` line per file. Each input is
-- formatted until the text stops changing (one pass is not idempotent)
-- and written to its output; stdout gets one line per file:
-- `ok`, `unchanged`, `parse` (the input does not parse) or `unstable` (no
-- fixed point in MAX_PASSES), a tab, and the input.
local cf = require("code_format")

local MAX_PASSES = 10

local request = assert(io.open(assert(arg[1], "a request file"), "rb"))
local options, jobs, in_files = {}, {}, false
for line in request:lines() do
    if not in_files then
        if line == "" then
            in_files = true
        else
            local key, value = line:match("^([^=]+)=(.*)$")
            if key then options[key] = value end
        end
    else
        local input, output = line:match("^(.-)\t(.*)$")
        if input then jobs[#jobs + 1] = {input, output} end
    end
end
request:close()
cf.set_default_config(options)

local function read(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("a")
    f:close()
    return text
end

for _, job in ipairs(jobs) do
    local input, output = job[1], job[2]
    local text = read(input)
    local status
    local ok, current = cf.format(input, text)
    if not ok then
        status = "parse"
    else
        local passes = 1
        while true do
            local again, next_text = cf.format(input, current)
            if not again then
                status = "parse"
                break
            end
            if next_text == current then
                status = current == text and "unchanged" or "ok"
                break
            end
            current, passes = next_text, passes + 1
            if passes >= MAX_PASSES then
                status = "unstable"
                break
            end
        end
        if status == "ok" then
            local f = assert(io.open(output, "wb"))
            f:write(current)
            f:close()
        end
    end
    io.write(status, "\t", input, "\n")
end

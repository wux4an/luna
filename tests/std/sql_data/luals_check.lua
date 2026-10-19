-- Compares LuaLS's diagnostics of main.lua (luals.sh) with its
-- `expect: <code>` marks: arg 1 the check's JSON, arg 2 the file.
local fs = require("@std.fs")
local json = require("@std.json")

local report = json.decode(assert(fs.read(arg[1])))
local expected, got = {}, {}
local n = 0
for line in (assert(fs.read(arg[2])) .. "\n"):gmatch("([^\n]*)\n") do
    n = n + 1
    local code = line:match("expect: ([%w%-]+)")
    if code then expected[n] = code end
end
for uri, list in pairs(report) do
    if uri:match("/main%.lua$") then
        for _, d in ipairs(list) do
            local line = d.range.start.line + 1
            got[line] = got[line] or {}
            got[line][#got[line] + 1] = d.code .. ": " .. d.message:gsub("\n.*", "")
        end
    end
end
local failures = 0
for line = 1, n do
    local codes = got[line] or {}
    local want = expected[line]
    local found = false
    for _, c in ipairs(codes) do
        if want and c:sub(1, #want + 1) == want .. ":" then found = true end
    end
    if want and not found then
        failures = failures + 1
        print(("line %d: %s expected, got %s"):format(line, want, #codes > 0 and table.concat(codes, "; ") or "nothing"))
    elseif not want and #codes > 0 then
        failures = failures + 1
        print(("line %d: unexpected %s"):format(line, table.concat(codes, "; ")))
    end
end
if failures > 0 then
    print(failures .. " problem(s)")
    os.exit(1)
end
print("row types: as expected")

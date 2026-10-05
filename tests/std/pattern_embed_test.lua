-- binaries.sh: skip (the patterns come from a table: embed.files needs literals in a binary)
-- @std.embed with the shared glob cases (tests/std/pattern_cases.lua):
-- the same answers as @std.pattern and fs.glob (docs/specs/std-pattern.md).
local embed = require("@std.embed")
local test = require("@std.test")

local CASES = dofile("tests/std/pattern_cases.lua")

test("embed.files matches the shared cases", function()
    for _, case in ipairs(CASES) do
        local files = embed.files("pattern_data/" .. case[1])
        local found = {}
        for _, p in ipairs(files:paths()) do found[#found + 1] = p:sub(#"pattern_data/" + 1) end
        table.sort(found)
        test.eq(found, case[2], case[1])
    end
end)

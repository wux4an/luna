-- luna.build.resolve: from the entry file to the list of modules of the binary.
local resolve = require("luna.build.resolve")

local FIXTURES = "tests/build/fixtures"

local failures = {}
local function case(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        failures[#failures + 1] = name .. ": " .. tostring(err)
    end
end

local function by_name(program)
    local modules = {}
    for _, m in ipairs(program.modules) do
        modules[m.name] = m
    end
    return modules
end

case("the entry is compiled with its path as chunkname", function()
    local program = assert(resolve.program(FIXTURES .. "/app/main.lua"))
    assert(program.entry.chunkname == "@" .. FIXTURES .. "/app/main.lua", program.entry.chunkname)
    assert(program.entry.bytecode:sub(1, 4) == "\27Lua")
end)

case("modules from the directory, nested, from lib/ and transitive", function()
    local modules = by_name(assert(resolve.program(FIXTURES .. "/app/main.lua")))
    assert(modules["util"].path == FIXTURES .. "/app/util.lua", modules["util"].path)
    assert(modules["pkg.sub"].path == FIXTURES .. "/app/pkg/sub.lua")
    assert(modules["helper"].path == FIXTURES .. "/app/lib/helper.lua")
    assert(modules["helper"].chunkname == "@" .. FIXTURES .. "/app/lib/helper.lua")
end)

case("cycles: each module only once", function()
    local program = assert(resolve.program(FIXTURES .. "/app/main.lua"))
    local modules, seen = by_name(program), {}
    assert(modules["cycle_a"] and modules["cycle_b"])
    for _, m in ipairs(program.modules) do
        assert(not seen[m.name], "duplicate: " .. m.name)
        seen[m.name] = true
    end
    assert(#program.modules == 5, "expected 5 modules, got " .. #program.modules)
end)

case("the Lua stdlib and strings/comments are not modules", function()
    local modules = by_name(assert(resolve.program(FIXTURES .. "/app/main.lua")))
    assert(modules["string"] == nil and modules["ignored"] == nil)
end)

case("deterministic order: DFS in require order", function()
    local names = {}
    for _, m in ipairs(assert(resolve.program(FIXTURES .. "/app/main.lua")).modules) do
        names[#names + 1] = m.name
    end
    assert(table.concat(names, ",") == "util,pkg.sub,helper,cycle_a,cycle_b", table.concat(names, ","))
end)

case("missing module: error with file:line and the paths tried", function()
    local program, err = resolve.program(FIXTURES .. "/missing/main.lua")
    assert(program == nil)
    assert(err:find(FIXTURES .. "/missing/main.lua:2:", 1, true), err)
    assert(err:find("does.not.exist", 1, true), err)
    assert(err:find(FIXTURES .. "/missing/does/not/exist.lua", 1, true), err)
    assert(err:find(FIXTURES .. "/missing/lib/does/not/exist.lua", 1, true), err)
end)

case("syntax error with file:line", function()
    local program, err = resolve.program(FIXTURES .. "/syntax/main.lua")
    assert(program == nil and err:find(FIXTURES .. "/syntax/main.lua:2:", 1, true), err)
end)

case("@std.cc cannot go into a binary", function()
    local program, err = resolve.program(FIXTURES .. "/stdcc/main.lua")
    assert(program == nil and err:find("@std.cc", 1, true) and err:find("luna run", 1, true), err)
end)

case("dynamic requires are warnings with file:line", function()
    local program = assert(resolve.program(FIXTURES .. "/dynamic/main.lua"))
    assert(#program.warnings == 2, "warnings: " .. #program.warnings)
    assert(program.warnings[1]:find(FIXTURES .. "/dynamic/main.lua:2:", 1, true), program.warnings[1])
    assert(program.warnings[2]:find(FIXTURES .. "/dynamic/main.lua:3:", 1, true), program.warnings[2])
end)

case("missing entry", function()
    local program, err = resolve.program(FIXTURES .. "/nope.lua")
    assert(program == nil and err:find("nope.lua", 1, true), err)
end)

if #failures > 0 then
    error(#failures .. " case(s) failed:\n  " .. table.concat(failures, "\n  "), 0)
end

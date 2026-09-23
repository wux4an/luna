-- luna.internal.compile: bytecode with the Lua 5.1.5 parser and require
-- detection on the compiled instructions.
local internal = require("luna.internal")

local failures = {}
local function case(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        failures[#failures + 1] = name .. ": " .. tostring(err)
    end
end

local function names_and_lines(list)
    local out = {}
    for i, r in ipairs(list) do
        out[i] = (r.name or "?") .. "@" .. r.line
    end
    return table.concat(out, ",")
end

case("the four literal forms", function()
    local result = assert(internal.compile(table.concat({
        'require "a"',
        "require 'b'",
        "require [[c]]",
        'require("d")',
    }, "\n"), "@main.lua"))
    assert(names_and_lines(result.requires) == "a@1,b@2,c@3,d@4", names_and_lines(result.requires))
    assert(#result.dynamic == 0)
end)

case("require inside nested functions", function()
    local result = assert(internal.compile(table.concat({
        "local function outer()",
        "  local function inner()",
        '    return require("deep.module").value',
        "  end",
        "  return inner",
        "end",
    }, "\n"), "@main.lua"))
    assert(names_and_lines(result.requires) == "deep.module@3", names_and_lines(result.requires))
end)

case("return require(...) (tail call) counts as literal", function()
    local result = assert(internal.compile('return require("tail")', "@main.lua"))
    assert(names_and_lines(result.requires) == "tail@1", names_and_lines(result.requires))
end)

case("comments and strings do not count", function()
    local result = assert(internal.compile(table.concat({
        '-- require("no")',
        '--[[ require "no" ]]',
        [[local s = "require('no')"]],
        'local t = [[require "no"]]',
    }, "\n"), "@main.lua"))
    assert(#result.requires == 0, names_and_lines(result.requires))
    assert(#result.dynamic == 0)
end)

case("non-static uses of require are dynamic", function()
    local result = assert(internal.compile(table.concat({
        "local name = 'x'",
        "require(name)",
        'require("a" .. "b")',
        'pcall(require, "optional")',
        "local r = require",
    }, "\n"), "@main.lua"))
    assert(#result.requires == 0, names_and_lines(result.requires))
    assert(names_and_lines(result.dynamic) == "?@2,?@3,?@4,?@5", names_and_lines(result.dynamic))
end)

case("a local require of the user is not reported", function()
    local result = assert(internal.compile(table.concat({
        "local function require(n) return n end",
        'require("not.a.module")',
    }, "\n"), "@main.lua"))
    assert(#result.requires == 0 and #result.dynamic == 0)
end)

case("the bytecode loads and runs", function()
    local result = assert(internal.compile("return 40 + 2", "@answer.lua"))
    assert(result.bytecode:sub(1, 4) == "\27Lua", "the bytecode signature is missing")
    local chunk = assert(loadstring(result.bytecode))
    assert(chunk() == 42)
end)

case("the bytecode keeps the chunkname for tracebacks", function()
    local result = assert(internal.compile('\n\nerror("boom")', "@src/app.lua"))
    local ok, err = pcall(assert(loadstring(result.bytecode)))
    assert(not ok and err:find("^src/app.lua:3: boom"), err)
end)

case("a syntax error returns nil and file:line", function()
    local result, err = internal.compile("local x = 1\nlocal = 2", "@src/bad.lua")
    assert(result == nil)
    assert(err:find("^src/bad.lua:2:"), err)
end)

if #failures > 0 then
    error(#failures .. " case(s) failed:\n  " .. table.concat(failures, "\n  "), 0)
end

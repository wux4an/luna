-- luna.internal.compile: bytecode with the Lua 5.1.5 parser and require
-- detection on the compiled instructions.
local internal = require("luna.internal")
local test = require("@std.test")

local function names_and_lines(list)
    local out = {}
    for i, r in ipairs(list) do
        out[i] = (r.name or "?") .. "@" .. r.line
    end
    return table.concat(out, ",")
end

test("the four literal forms", function()
    local result = assert(internal.compile(table.concat({
        'require "a"',
        "require 'b'",
        "require [[c]]",
        'require("d")',
    }, "\n"), "@main.lua"))
    assert(names_and_lines(result.requires) == "a@1,b@2,c@3,d@4", names_and_lines(result.requires))
    assert(#result.dynamic == 0)
end)

test("require inside nested functions", function()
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

test("return require(...) (tail call) counts as literal", function()
    local result = assert(internal.compile('return require("tail")', "@main.lua"))
    assert(names_and_lines(result.requires) == "tail@1", names_and_lines(result.requires))
end)

test("comments and strings do not count", function()
    local result = assert(internal.compile(table.concat({
        '-- require("no")',
        '--[[ require "no" ]]',
        [[local s = "require('no')"]],
        'local t = [[require "no"]]',
    }, "\n"), "@main.lua"))
    assert(#result.requires == 0, names_and_lines(result.requires))
    assert(#result.dynamic == 0)
end)

test("non-static uses of require are dynamic", function()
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

test("a local require of the user is not reported", function()
    local result = assert(internal.compile(table.concat({
        "local function require(n) return n end",
        'require("not.a.module")',
    }, "\n"), "@main.lua"))
    assert(#result.requires == 0 and #result.dynamic == 0)
end)

test("the bytecode loads and runs", function()
    local result = assert(internal.compile("return 40 + 2", "@answer.lua"))
    assert(result.bytecode:sub(1, 4) == "\27Lua", "the bytecode signature is missing")
    local chunk = assert(loadstring(result.bytecode))
    assert(chunk() == 42)
end)

test("the bytecode keeps the chunkname for tracebacks", function()
    local result = assert(internal.compile('\n\nerror("boom")', "@src/app.lua"))
    local ok, err = pcall(assert(loadstring(result.bytecode)))
    assert(not ok and err:find("^src/app.lua:3: boom"), err)
end)

test("a syntax error returns nil and file:line", function()
    local result, err = internal.compile("local x = 1\nlocal = 2", "@src/bad.lua")
    assert(result == nil)
    assert(err:find("^src/bad.lua:2:"), err)
end)

-- @std.embed declarations (docs/specs/std-embed.md).
local function decls(source)
    local result = assert(internal.compile(source, "@main.lua"))
    local out = {}
    for i, d in ipairs(result.embeds) do
        out[i] = ("%s@%d:%s"):format(d.kind, d.line, table.concat(d.patterns, "|"))
    end
    local errors = {}
    for i, e in ipairs(result.embed_errors) do
        errors[i] = e.line .. ":" .. e.message
    end
    return table.concat(out, ","), table.concat(errors, ",")
end

local function lines(...)
    return table.concat({...}, "\n")
end

test("embed: chained on the require, several patterns", function()
    test.eq({decls('local s = require("@std.embed").files("a", "b/*.txt")')}, {"files@1:a|b/*.txt", ""})
end)

test("embed: through a local, files and file, std.embed alias", function()
    test.eq({decls(lines(
        'local embed = require("std.embed")',
        'local static = embed.files("static")',
        'local schema = embed.file("schema.sql")'))},
        {"files@2:static,file@3:schema.sql", ""})
end)

test("embed: through upvalues, in nested functions", function()
    test.eq({decls(lines(
        'local embed = require("@std.embed")',
        "local function outer()",
        "    return function()",
        '        return embed.file("deep.txt")',
        "    end",
        "end",
        'local function f() return embed.files("x", "y") end'))},
        {"file@4:deep.txt,files@7:x|y", ""})
end)

test("embed: non-literal arguments and wrong calls are errors with the line", function()
    local _, errors = decls(lines(
        'local embed = require("@std.embed")',
        'local name = "x"',
        "embed.files(name)",
        'embed.file("a", "b")',
        'embed:files("c")',
        "embed.files()"))
    test.eq(errors, table.concat({
        "3:embed.files needs literal string arguments",
        "4:embed.file needs exactly one literal string argument",
        "5:use embed.files(...), not embed:files(...)",
        "6:embed.files needs literal string arguments",
    }, ","))
end)

test("embed: other objects with a files field are not declarations", function()
    test.eq({decls(lines(
        "local t = {files = function() end}",
        't.files("x")',
        'local e = require("@std.embed")',
        "e = t",
        'e.files("y")',
        'local text = io.open("f"):read("*a")'))},
        {"", ""})
end)

test("a table of 40000 items compiles (SETLIST keeps its count in the next word)", function()
  local items = {}
  for i = 1, 40000 do items[i] = "1" end
  local source = "local t = {" .. table.concat(items, ",") .. '}\nlocal x = require("big")\nreturn t, x\n'
  local compiled = assert(require("luna.internal").compile(source, "=big"))
  test.eq(compiled.requires[1].name, "big")
end)

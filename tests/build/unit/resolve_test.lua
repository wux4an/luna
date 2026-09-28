-- luna.build.resolve: from the entry file to the list of modules of the binary.
local resolve = require("luna.build.resolve")
local test = require("@std.test")

local FIXTURES = "tests/build/fixtures"

local function by_name(program)
    local modules = {}
    for _, m in ipairs(program.modules) do
        modules[m.name] = m
    end
    return modules
end

test("the entry is compiled with its path as chunkname", function()
    local program = assert(resolve.program(FIXTURES .. "/app/main.lua"))
    assert(program.entry.chunkname == "@" .. FIXTURES .. "/app/main.lua", program.entry.chunkname)
    assert(program.entry.bytecode:sub(1, 4) == "\27Lua")
end)

test("modules from the directory, nested, from lib/ and transitive", function()
    local modules = by_name(assert(resolve.program(FIXTURES .. "/app/main.lua")))
    assert(modules["util"].path == FIXTURES .. "/app/util.lua", modules["util"].path)
    assert(modules["pkg.sub"].path == FIXTURES .. "/app/pkg/sub.lua")
    assert(modules["helper"].path == FIXTURES .. "/app/lib/helper.lua")
    assert(modules["helper"].chunkname == "@" .. FIXTURES .. "/app/lib/helper.lua")
end)

test("cycles: each module only once", function()
    local program = assert(resolve.program(FIXTURES .. "/app/main.lua"))
    local modules, seen = by_name(program), {}
    assert(modules["cycle_a"] and modules["cycle_b"])
    for _, m in ipairs(program.modules) do
        assert(not seen[m.name], "duplicate: " .. m.name)
        seen[m.name] = true
    end
    assert(#program.modules == 5, "expected 5 modules, got " .. #program.modules)
end)

test("the Lua stdlib and strings/comments are not modules", function()
    local modules = by_name(assert(resolve.program(FIXTURES .. "/app/main.lua")))
    assert(modules["string"] == nil and modules["ignored"] == nil)
end)

test("deterministic order: DFS in require order", function()
    local names = {}
    for _, m in ipairs(assert(resolve.program(FIXTURES .. "/app/main.lua")).modules) do
        names[#names + 1] = m.name
    end
    assert(table.concat(names, ",") == "util,pkg.sub,helper,cycle_a,cycle_b", table.concat(names, ","))
end)

test("missing module: error with file:line and the paths tried", function()
    local program, err = resolve.program(FIXTURES .. "/missing/main.lua")
    assert(program == nil)
    assert(err:find(FIXTURES .. "/missing/main.lua:2:", 1, true), err)
    assert(err:find("does.not.exist", 1, true), err)
    assert(err:find(FIXTURES .. "/missing/does/not/exist.lua", 1, true), err)
    assert(err:find(FIXTURES .. "/missing/lib/does/not/exist.lua", 1, true), err)
end)

test("syntax error with file:line", function()
    local program, err = resolve.program(FIXTURES .. "/syntax/main.lua")
    assert(program == nil and err:find(FIXTURES .. "/syntax/main.lua:2:", 1, true), err)
end)

test("@std.cc cannot go into a binary", function()
    local program, err = resolve.program(FIXTURES .. "/stdcc/main.lua")
    assert(program == nil and err:find("@std.cc", 1, true) and err:find("luna run", 1, true), err)
end)

test("Lua @std: goes in once, under its canonical name, from the embedded copy", function()
    local program = assert(resolve.program(FIXTURES .. "/stdlua/main.lua"))
    test.eq(#program.modules, 1)
    local module = program.modules[1]
    test.eq(module.name, "@std.test")
    test.eq(module.chunkname, "@std/test.lua")
    test.eq(module.path, nil)
    test.eq(module.bytecode:sub(1, 4), "\27Lua")
end)

test("native @std: goes to natives, once, without bytecode", function()
    local program = assert(resolve.program(FIXTURES .. "/stdjson/main.lua"))
    test.eq(program.natives, {"json"})
    test.eq(#program.modules, 0)
end)

test("no native @std modules: empty natives", function()
    test.eq(assert(resolve.program(FIXTURES .. "/app/main.lua")).natives, {})
end)

test("@std.embed declarations: per file, with chunkname and directory", function()
    local program = assert(resolve.program(FIXTURES .. "/embed/main.lua"))
    test.eq(program.natives, {"embed"})
    test.eq(program.embeds, {
        {chunkname = "@" .. FIXTURES .. "/embed/main.lua", dir = FIXTURES .. "/embed",
         line = 6, kind = "files", patterns = {"assets"}},
        {chunkname = "@" .. FIXTURES .. "/embed/main.lua", dir = FIXTURES .. "/embed",
         line = 7, kind = "file", patterns = {"assets/greeting.txt"}},
        {chunkname = "@" .. FIXTURES .. "/embed/lib/banner.lua", dir = FIXTURES .. "/embed/lib",
         line = 1, kind = "file", patterns = {"banner.txt"}},
    })
end)

test("@std.embed: a non-literal declaration is an error with file:line", function()
    local program, err = resolve.program(FIXTURES .. "/embed_dynamic/main.lua")
    test.eq(program, nil)
    test.eq(err, FIXTURES .. "/embed_dynamic/main.lua:3: embed.files needs literal string arguments")
end)

test("unknown @std: error with file:line", function()
    local program, err = resolve.program(FIXTURES .. "/stdunknown/main.lua")
    test.eq(program, nil)
    test.ok(err:find(FIXTURES .. "/stdunknown/main.lua:2: unknown @std module: @std.nope", 1, true), err)
end)

test("dynamic requires are warnings with file:line", function()
    local program = assert(resolve.program(FIXTURES .. "/dynamic/main.lua"))
    assert(#program.warnings == 2, "warnings: " .. #program.warnings)
    assert(program.warnings[1]:find(FIXTURES .. "/dynamic/main.lua:2:", 1, true), program.warnings[1])
    assert(program.warnings[2]:find(FIXTURES .. "/dynamic/main.lua:3:", 1, true), program.warnings[2])
end)

test("missing entry", function()
    local program, err = resolve.program(FIXTURES .. "/nope.lua")
    assert(program == nil and err:find("nope.lua", 1, true), err)
end)

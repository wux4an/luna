-- luna.build.codegen: the main.c of a binary.
local codegen = require("luna.build.codegen")
local test = require("@std.test")

test("c_string escapes quotes, backslashes, control, UTF-8 and ?", function()
    assert(codegen.c_string('a"b') == '"a\\042b"', codegen.c_string('a"b'))
    assert(codegen.c_string("a\\b") == '"a\\134b"')
    assert(codegen.c_string("a\nb") == '"a\\012b"')
    assert(codegen.c_string("ï") == '"\\303\\257"', codegen.c_string("ï"))
    assert(codegen.c_string("??=") == '"\\077\\077="', codegen.c_string("??="))
    assert(codegen.c_string("@src/app.lua") == '"@src/app.lua"')
end)

test("no modules: one-element tables and counts 0", function()
    local c = codegen.main_c({entry = {chunkname = "@main.lua", bytecode = "\27Lua"}, modules = {}, natives = {}})
    assert(c:find("modules[1] = {{0, 0, 0, 0}}", 1, true), c)
    assert(c:find("natives[1] = {{0, 0}}", 1, true), c)
    assert(c:find("&entry, modules, 0, natives, 0)", 1, true), c)
    assert(not c:find("luaopen_", 1, true), c)
    assert(c:find("27,76,117,97", 1, true), "the entry bytes are missing")
end)

test("with modules: name, chunkname and count", function()
    local c = codegen.main_c({
        entry = {chunkname = "@main.lua", bytecode = "x"},
        modules = {
            {name = "util", chunkname = "@./util.lua", bytecode = "y"},
            {name = "pkg.sub", chunkname = "@./pkg/sub.lua", bytecode = "z"},
        },
    })
    assert(c:find('{"util", "@./util.lua", module_1, sizeof(module_1)}', 1, true), c)
    assert(c:find('{"pkg.sub", "@./pkg/sub.lua", module_2, sizeof(module_2)}', 1, true), c)
    assert(c:find("&entry, modules, 2, natives, 0)", 1, true), c)
end)

test("with native modules: declares their luaopen and registers them under the canonical name", function()
    local c = codegen.main_c({
        entry = {chunkname = "@main.lua", bytecode = "x"}, modules = {}, natives = {"json"},
    })
    assert(c:find("int luaopen_std_json(lua_State *L);", 1, true), c)
    assert(c:find('{"@std.json", luaopen_std_json},', 1, true), c)
    assert(c:find("&entry, modules, 0, natives, 1)", 1, true), c)
end)

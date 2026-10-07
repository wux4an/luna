-- luna.cmd.build.codegen: the main.c of a binary.
local codegen = require("luna.cmd.build.codegen")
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
    assert(c:find("&entry, modules, 0, natives, 0, embeds, 0)", 1, true), c)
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
    assert(c:find("&entry, modules, 2, natives, 0, embeds, 0)", 1, true), c)
end)

test("without embedded files: an empty declaration table", function()
    local c = codegen.main_c({entry = {chunkname = "@main.lua", bytecode = "x"}, modules = {}, natives = {}})
    assert(c:find("embeds[1] = {{0, 0, 0, 0}}", 1, true), c)
    assert(c:find(", natives, 0, embeds, 0)", 1, true), c)
    assert(not c:find("#embed", 1, true), c)
end)

test("with embedded files: one #embed per file, declarations keyed by chunkname and patterns", function()
    local c = codegen.main_c({
        entry = {chunkname = "@main.lua", bytecode = "x"}, modules = {}, natives = {"embed"},
        embed = {
            files = {{path = "/abs/a.txt", size = 3}, {path = "/abs/empty.txt", size = 0}},
            decls = {
                {chunkname = "@main.lua", patterns = {"a.txt", "empty.txt"},
                 entries = {{path = "a.txt", file = 1}, {path = "empty.txt", file = 2}}},
                {chunkname = "@lib/x.lua", patterns = {"a.txt"}, entries = {{path = "a.txt", file = 1}}},
            },
        },
    })
    assert(c:find('static const unsigned char embed_data_1[] = {\n#embed "/abs/a.txt"\n};', 1, true), c)
    assert(c:find("static const unsigned char embed_data_2[1] = {0};", 1, true), c)
    assert(c:find('{"a.txt", embed_data_1, sizeof(embed_data_1)},', 1, true), c)
    assert(c:find('{"empty.txt", embed_data_2, 0},', 1, true), c)
    assert(c:find('{"@main.lua", "a.txt\\012empty.txt", embed_files_1, 2},', 1, true), c)
    assert(c:find('{"@lib/x.lua", "a.txt", embed_files_2, 1},', 1, true), c)
    assert(c:find(", natives, 1, embeds, 2)", 1, true), c)
end)

test("with native modules: declares their luaopen and registers them under the canonical name", function()
    local c = codegen.main_c({
        entry = {chunkname = "@main.lua", bytecode = "x"}, modules = {}, natives = {"json"},
    })
    assert(c:find("int luaopen_std_json(lua_State *L);", 1, true), c)
    assert(c:find('{"@std.json", luaopen_std_json},', 1, true), c)
    assert(c:find("&entry, modules, 0, natives, 1, embeds, 0)", 1, true), c)
end)

test("the core of a mixed module: luaopen_std_<name>_native under @std.<name>.native", function()
    local c = codegen.main_c({
        entry = {chunkname = "@main.lua", bytecode = "x"}, modules = {}, natives = {"fs.native"},
    })
    assert(c:find("int luaopen_std_fs_native(lua_State *L);", 1, true), c)
    assert(c:find('{"@std.fs.native", luaopen_std_fs_native},', 1, true), c)
end)

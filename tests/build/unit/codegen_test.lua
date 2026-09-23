-- luna.build.codegen: the main.c of a binary.
local codegen = require("luna.build.codegen")

local failures = {}
local function case(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        failures[#failures + 1] = name .. ": " .. tostring(err)
    end
end

case("c_string escapes quotes, backslashes, control, UTF-8 and ?", function()
    assert(codegen.c_string('a"b') == '"a\\042b"', codegen.c_string('a"b'))
    assert(codegen.c_string("a\\b") == '"a\\134b"')
    assert(codegen.c_string("a\nb") == '"a\\012b"')
    assert(codegen.c_string("ï") == '"\\303\\257"', codegen.c_string("ï"))
    assert(codegen.c_string("??=") == '"\\077\\077="', codegen.c_string("??="))
    assert(codegen.c_string("@src/app.lua") == '"@src/app.lua"')
end)

case("no modules: one-element table and count 0", function()
    local c = codegen.main_c({entry = {chunkname = "@main.lua", bytecode = "\27Lua"}, modules = {}})
    assert(c:find("modules[1] = {{0, 0, 0, 0}}", 1, true), c)
    assert(c:find("&entry, modules, 0)", 1, true), c)
    assert(c:find("27,76,117,97", 1, true), "the entry bytes are missing")
end)

case("with modules: name, chunkname and count", function()
    local c = codegen.main_c({
        entry = {chunkname = "@main.lua", bytecode = "x"},
        modules = {
            {name = "util", chunkname = "@./util.lua", bytecode = "y"},
            {name = "pkg.sub", chunkname = "@./pkg/sub.lua", bytecode = "z"},
        },
    })
    assert(c:find('{"util", "@./util.lua", module_1, sizeof(module_1)}', 1, true), c)
    assert(c:find('{"pkg.sub", "@./pkg/sub.lua", module_2, sizeof(module_2)}', 1, true), c)
    assert(c:find("&entry, modules, 2)", 1, true), c)
end)

if #failures > 0 then
    error(#failures .. " case(s) failed:\n  " .. table.concat(failures, "\n  "), 0)
end

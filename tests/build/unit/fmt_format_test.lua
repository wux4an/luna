-- luna fmt's driver (luna.cmd.fmt.format): one LuaLS formats every file
-- with luna's script, to a fixed point; nothing is written here.
local format = require("luna.cmd.fmt.format")
local fs = require("@std.fs")
local style = require("luna.cmd.fmt.style")
local test = require("@std.test")

local DEFAULT = (style.resolve(nil))

local function files(map)
    local dir = assert(fs.temp_dir())
    local list = {}
    for name, text in pairs(map) do
        assert(fs.write(dir .. "/" .. name, text))
        list[#list + 1] = dir .. "/" .. name
    end
    table.sort(list)
    return dir, list
end

test("the default style, every status, one LuaLS for every file", function()
    local dir, list = files({
        ["a.lua"] = "local t = {a=1,b=2}\nlocal function f ( x ) return x..'y' end\nprint (f'z')\n",
        ["b.lua"] = 'local t = { a = 1 }\nprint(t)\n',
        ["c.lua"] = "local x = = 1\n",
    })
    local results = assert(format.files(list, DEFAULT))
    test.eq(results[dir .. "/a.lua"], {status = "ok", text = 'local t = { a = 1, b = 2 }\n'
        .. 'local function f(x) return x .. "y" end\nprint(f("z"))\n'})
    test.eq(results[dir .. "/b.lua"], {status = "unchanged"})
    test.eq(results[dir .. "/c.lua"], {status = "parse"})
    test.eq(fs.read(dir .. "/a.lua"), "local t = {a=1,b=2}\nlocal function f ( x ) return x..'y' end\nprint (f'z')\n",
        "the driver writes nothing")
    fs.remove(dir, {recursive = true})
end)

test("a result is a fixed point: formatted again, it does not change", function()
    local long = "with_session({ ['main.lua'] = 'print(\"broken\"\\n' }, { 'run', '--watch', 'main.lua' }, "
        .. "function(session, write)\n    session:expect('exited with code 1')\n    write('main.lua', 'x')\nend)\n"
    local dir, list = files({["a.lua"] = long})
    local first = assert(format.files(list, DEFAULT))[list[1]]
    test.eq(first.status, "ok")
    assert(fs.write(list[1], first.text))
    test.eq(assert(format.files(list, DEFAULT))[list[1]], {status = "unchanged"})
    fs.remove(dir, {recursive = true})
end)

test("the style's options reach the formatter", function()
    local dir, list = files({["a.lua"] = "local t = {a=1}\nif x then\n  y()\nend\n"})
    local options = style.resolve({indent_size = 4, space_around_table_field_list = false})
    test.eq(assert(format.files(list, options))[list[1]].text, "local t = {a = 1}\nif x then\n    y()\nend\n")
    fs.remove(dir, {recursive = true})
end)

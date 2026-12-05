-- The stand-in engine: a plain Lua 5.1, core Lua only.
local fs = require("@std.fs")
local test = require("@std.test")
local engine = require("lib.engine")

test("the stand-in engine runs a file with core Lua only", function()
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/probe.lua", [[
    print(_VERSION)
    print(type(io.open), type(os.getenv), type(string.format), type(table.concat), type(math.floor))
    print(type(package.loaders), type(package.searchers), type(jit), type(bit), type(socket))
  ]]))
  local result = engine.run({ "probe.lua" }, { cwd = dir })
  test.eq(result.code, 0, result.stderr)
  test.eq(result.stdout, "Lua 5.1\nfunction\tfunction\tfunction\tfunction\tfunction\ntable\tnil\tnil\tnil\tnil\n")
  fs.remove(dir, { recursive = true })
end)

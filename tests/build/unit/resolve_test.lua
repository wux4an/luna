-- luna.cmd.build.resolve: from the entry file to the list of modules of the binary.
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local fs = require("@std.fs")
local test = require("@std.test")
local resolve = require("luna.cmd.build.resolve")

-- A copy outside the repository, whose root has a Luna.toml: the fixtures here are
-- single files, which a project root would give other chunknames.
local FIXTURES = assert(fs.temp_dir({ prefix = "luna-resolve-" }))
assert(fs.copy("tests/build/fixtures", FIXTURES, { recursive = true, overwrite = true }))
test.after_all(function() fs.remove(FIXTURES, { recursive = true }) end)

local function by_name(program)
  local modules = {}
  for _, m in ipairs(program.modules) do
    modules[m.name] = m
  end
  return modules
end

test("chunknames are relative to the entry's directory outside a project", function()
  local program = assert(resolve.program(FIXTURES .. "/app/main.lua"))
  test.eq(program.entry.chunkname, "@main.lua")
  test.eq(program.root, fs.realpath(FIXTURES .. "/app"))
  assert(program.entry.bytecode:sub(1, 4) == "\27Lua")
end)

test("chunknames are relative to the project root inside a project", function()
  local program = assert(resolve.program("tests/project/fixtures/app/src/main.lua"))
  test.eq(program.entry.chunkname, "@src/main.lua")
  test.eq(program.root, fs.realpath("tests/project/fixtures/app"))
end)

test("syntax errors name the file as it was given", function()
  local program, err = resolve.program(FIXTURES .. "/syntax/main.lua")
  test.eq(program, nil)
  test.eq(err:sub(1, #FIXTURES + #"/syntax/main.lua:2:"), FIXTURES .. "/syntax/main.lua:2:", err)
end)

test("modules from the directory, nested, from lib/ and transitive", function()
  local modules = by_name(assert(resolve.program(FIXTURES .. "/app/main.lua")))
  assert(modules["util"].path == FIXTURES .. "/app/util.lua", modules["util"].path)
  assert(modules["pkg.sub"].path == FIXTURES .. "/app/pkg/sub.lua")
  assert(modules["helper"].path == FIXTURES .. "/app/lib/helper.lua")
  test.eq(modules["helper"].chunkname, "@lib/helper.lua")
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
  test.eq(module.name, "@std.tablex")
  test.eq(module.chunkname, "@std/tablex.lua")
  test.eq(module.path, nil)
  test.eq(module.bytecode:sub(1, 4), "\27Lua")
end)

test("native @std: goes to natives, once, without bytecode", function()
  local program = assert(resolve.program(FIXTURES .. "/stdnative/main.lua"))
  test.eq(program.natives, { "int64" })
  test.eq(#program.modules, 0)
end)

test("a mixed @std module brings its core and the modules it requires", function()
  local program = assert(resolve.program(FIXTURES .. "/stdjson/main.lua"))
  test.eq(program.natives, { "json.native", "int64" })
  test.ok(by_name(program)["@std.json"], "the Lua part is a module")
end)

test("mixed @std: the Lua part from the embedded copy, its core to natives", function()
  local program = assert(resolve.program(FIXTURES .. "/stdmixed/main.lua"))
  local modules = by_name(program)
  test.ok(modules["@std.fs"], "the Lua part is a module")
  test.eq(modules["@std.fs"].chunkname, "@std/fs.lua")
  test.eq(modules["std.fs"], nil)
  test.eq(program.natives, { "fs.native" })
end)

test("the core of a mixed @std module cannot be required by a program", function()
  local program, err = resolve.program(FIXTURES .. "/stdcore/main.lua")
  test.eq(program, nil)
  test.ok(err:find(FIXTURES .. "/stdcore/main.lua:2: @std.fs.native is internal to @std.fs", 1, true), err)
end)

test("a part of a core (@std.<x>.native.<part>) is internal too", function()
  local program, err = resolve.program(FIXTURES .. "/stdpart/main.lua")
  test.eq(program, nil)
  test.ok(err:find(FIXTURES .. "/stdpart/main.lua:2: @std.crypto.native.tls is internal to @std.crypto", 1, true),
    err)
end)

test("an internal submodule (@std.<x>.internal.<part>) is internal too", function()
  local program, err = resolve.program(FIXTURES .. "/stdinternal/main.lua")
  test.eq(program, nil)
  test.ok(err:find(FIXTURES .. "/stdinternal/main.lua:2: @std.http.internal.status is internal to @std.http", 1,
    true), err)
end)

test("a compression format brings only its library's part", function()
  test.eq(assert(resolve.program(FIXTURES .. "/stdgzip/main.lua")).natives, { "compress.native.zlib" })
end)

test("@std.tls brings crypto's core and its TLS part", function()
  local natives = assert(resolve.program(FIXTURES .. "/stdtls/main.lua")).natives
  local found = {}
  for _, name in ipairs(natives) do found[name] = true end
  test.ok(found["crypto.native"] and found["crypto.native.tls"] and found["net.native"], table.concat(natives, " "))
end)

test("no native @std modules: empty natives", function()
  test.eq(assert(resolve.program(FIXTURES .. "/app/main.lua")).natives, {})
end)

test("@std.embed declarations: per file, with chunkname and directory", function()
  local program = assert(resolve.program(FIXTURES .. "/embed/main.lua"))
  test.eq(program.natives, { "embed" })
  test.eq(program.embeds, {
    {
      chunkname = "@main.lua",
      file = FIXTURES .. "/embed/main.lua",
      dir = FIXTURES .. "/embed",
      line = 6,
      kind = "files",
      patterns = { "assets" },
    },
    {
      chunkname = "@main.lua",
      file = FIXTURES .. "/embed/main.lua",
      dir = FIXTURES .. "/embed",
      line = 7,
      kind = "file",
      patterns = { "assets/greeting.txt" },
    },
    {
      chunkname = "@lib/banner.lua",
      file = FIXTURES .. "/embed/lib/banner.lua",
      dir = FIXTURES .. "/embed/lib",
      line = 1,
      kind = "file",
      patterns = { "banner.txt" },
    },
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

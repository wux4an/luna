-- `luna doc <name>` (internals/specs/luna-doc.md): one name in the terminal, the
-- project's first, then @std's; Markdown on a pipe, as here.
local env = require("@std.env")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local PROJECT = "tests/doc/fixtures/project"

local function doc(...)
  return assert(process.run({ LUNA, "doc", ... }, {
    cwd = PROJECT, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

test("a function of the project: its signature, docs, parameters and returns", function()
  local r = doc("greet.hello")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("# `greet.hello`", 1, true), r.stdout)
  test.ok(r.stdout:find('function greet.hello(name: string, lang?: "en"|"es")', 1, true), r.stdout)
  test.ok(r.stdout:find("- `name` `string` — who to greet", 1, true), r.stdout)
  test.ok(r.stdout:find("since 1.2.0", 1, true), r.stdout)
end)

test("a type: its parent, fields (inherited marked) and methods", function()
  local r = doc("User")
  test.ok(r.stdout:find("Extends `Person`", 1, true), r.stdout)
  test.ok(r.stdout:find("- `name` `string` — the person's name *(from Person)*", 1, true), r.stdout)
  test.ok(r.stdout:find("- `User:greeting` — How the user is greeted.", 1, true), r.stdout)
  test.eq(doc("User:greeting").code, 0)
end)

test("@std's names, by every name they have, with their errors", function()
  for _, name in ipairs({ "fs.read", "@std.fs.read", "std.fs.read" }) do
    local r = doc(name)
    test.eq(r.code, 0, name .. ": " .. r.stderr)
    test.ok(r.stdout:find("# `@std.fs.read`", 1, true), r.stdout)
    test.ok(r.stdout:find("## Errors", 1, true), r.stdout)
  end
end)

test("an unknown name: E0711 and the nearest name", function()
  local r = doc("greet.helo")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E0711", 1, true), r.stderr)
  test.ok(r.stderr:find("did you mean greet.hello?", 1, true), r.stderr)
end)

test("an unknown name: the nearest name comes from the models the lookup reached", function()
  local r = doc("greet.nope")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("nothing is documented as greet.nope", 1, true), r.stderr)
  test.ok(not r.stderr:find("did you mean", 1, true), r.stderr)
  for name, hint in pairs({ ["@std.fs.rea"] = "@std.fs.read", ["fs.rea"] = "fs.read", ["std.fs.rea"] = "std.fs.read" }) do
    r = doc(name)
    test.eq(r.code, 1, name)
    test.ok(r.stderr:find("E0711", 1, true), r.stderr)
    test.ok(r.stderr:find("did you mean " .. hint .. "?", 1, true), r.stderr)
  end
end)

-- The lookup builds a model (a LuaLS run, or its cached report) only when it
-- reaches it, and never twice: an unknown name costs what a known one does
-- (decision 44). Counted through model.cached, which every model goes through
-- (built, or read back from the cache: decision 45).
local function builds(name)
  local model = require("luna.cmd.doc.model")
  local terminal = require("luna.cmd.doc.terminal")
  local config = require("luna.cmd.lib.config")
  local count = 0
  local original = model.cached
  model.cached = function(...)
    count = count + 1
    return original(...)
  end
  local root = assert(config.find(PROJECT))
  local project = assert(config.load(root))
  local sources = terminal.sources(name, {
    project = function() return model.build({ project = project }) end,
    std = model.std,
    std_modules = model.std_modules(),
  })
  local out = assert(io.tmpfile())
  local ok, message, code = terminal.show(name, { sources = sources, out = out })
  model.cached = original
  out:close()
  return count, #sources, ok, message, code
end

test("a name costs one model build, known or not; fs.read costs the project's and @std's", function()
  local known, unknown = builds("greet.hello"), builds("greet.nope")
  test.eq(known, 1)
  test.eq(unknown, known)
  test.eq(builds("nothing"), 1)
  local std_known = builds("@std.fs.read")
  test.eq(std_known, 1)
  test.eq((builds("@std.nope")), std_known)
  test.eq((builds("std.fs.nope")), std_known)
  -- A bare name of @std (a module of @std is its first part): project, then @std.
  test.eq(builds("fs.nope"), 2)
  test.eq(builds("fs.read"), 2)
  -- A name found in the project builds nothing else, even one @std has too.
  local _, sources = builds("greet.hello")
  test.eq(sources, 1)
end)

test("the unknown name is E0711 with the nearest name, built from the models reached", function()
  local _, _, ok, message, code = builds("greet.helo")
  test.eq(ok, nil)
  test.eq(code, "E0711")
  test.ok(message:find("did you mean greet.hello?", 1, true), message)
  _, _, ok, message, code = builds("@std.fs.rea")
  test.eq(code, "E0711")
  test.ok(message:find("did you mean @std.fs.read?", 1, true), message)
end)

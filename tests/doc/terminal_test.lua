-- `luna doc <name>` (docs/specs/luna-doc.md): one name in the terminal, the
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

test("no name: the project's programs and modules", function()
  local r = doc()
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("# greeter", 1, true), r.stdout)
  test.ok(r.stdout:find("- `greet` — Greetings in several languages.", 1, true), r.stdout)
  test.ok(r.stdout:find("- `src/main.lua` — Greets the person named on the command line.", 1, true), r.stdout)
end)

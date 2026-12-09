-- luna doc --format md|json (internals/specs/luna-doc.md): the model as JSON,
-- the same bytes every time, and Markdown files linked to each other.
local env = require("@std.env")
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local PROJECT = "tests/doc/fixtures/project"

local function doc(...)
  return assert(process.run({ LUNA, "doc", ... }, {
    cwd = PROJECT, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

test("--format json -o -: the model, keys sorted, the same bytes twice", function()
  local first, second = doc("--format", "json", "-o", "-"), doc("--format", "json", "-o", "-")
  test.eq(first.code, 0, first.stderr)
  test.eq(first.stdout, second.stdout)
  local m = assert(json.decode(first.stdout))
  test.eq(m.model, 1)
  test.eq(m.names, nil)
  test.ok(first.stdout:find('"functions": []', 1, true), "empty lists are []")
  test.ok(not first.stdout:find(fs.realpath(PROJECT), 1, true), "no absolute path")
end)

test("--format md -o dir: an index, a file per module and type, items in full, linked", function()
  local dir = assert(fs.temp_dir())
  local r = doc("--format", "md", "-o", dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("luna doc: 8 file(s)", 1, true), r.stdout)
  local greet = assert(fs.read(dir .. "/greet.md"))
  test.ok(greet:find("- [`greet.hello`](greet.md) — Greets someone by name.", 1, true), greet)
  test.ok(greet:find("## `greet.hello`", 1, true), greet)
  test.ok(greet:find("### Parameters", 1, true), greet)
  test.ok(assert(fs.read(dir .. "/User.case.md")):find("## `User:greeting`", 1, true))
  test.ok(assert(fs.read(dir .. "/index.md")):find("- `greet` — Greetings in several languages.", 1, true))
  fs.remove(dir, { recursive = true })
end)

test("--format md -o -: every file on stdout, the index first", function()
  local r = doc("--format", "md", "-o", "-")
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout:sub(1, 9), "# greeter")
end)

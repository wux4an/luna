-- luna doc --coverage (internals/specs/luna-doc.md): per module, the public
-- items with docs and the functions with an example.
local env = require("@std.env")
local process = require("@std.process")
local test = require("@std.test")
local coverage = require("luna.cmd.doc.coverage")

local LUNA = os.getenv("LUNA") or assert(env.executable())

test("compute: public items, documented ones, functions with an example; programs left out", function()
  local m = {
    modules = {
      {
        name = "a",
        kind = "table",
        doc = "A.",
        functions = {
          { path = "a.f", doc = "F.\n\n```lua\na.f()\n```" },
          { path = "a.g", doc = "" },
          { path = "a._h", doc = "", private = true },
        },
        values = { { path = "a.v", doc = "" } },
      },
      { name = "src/main.lua", kind = "program", doc = "", functions = {}, values = {} },
    },
    types = { {
      name = "T",
      module = "a",
      doc = "T.",
      methods = { { path = "T:m", doc = "M.", examples = { "x.lua" } } },
      fields = { { path = "T.x", doc = "" }, { path = "T.y", doc = "", from = "P" } },
    } },
  }
  local rows, total = coverage.compute(m)
  test.eq(#rows, 1)
  test.eq(rows[1], { name = "a", items = 7, documented = 4, functions = 3, examples = 2 })
  test.eq(total.items, 7)
  test.eq(
    coverage.render(rows, total, { module = "module", docs = "documented", examples = "with examples", total = "total" }),
    "module  documented  with examples\na       4/7  57%    2/3  67%\ntotal   4/7  57%    2/3  67%\n")
end)

test("luna doc --coverage on a project", function()
  local r = assert(process.run({ LUNA, "doc", "--coverage" }, {
    cwd = "tests/doc/fixtures/project",
    clear_env = true,
    env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
    timeout = 300,
  }))
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("^module%s+documented%s+with examples\n"), r.stdout)
  test.ok(r.stdout:find("\ngreet%s+%d+/%d+"), r.stdout)
  test.ok(r.stdout:find("\ntotal%s+"), r.stdout)
end)

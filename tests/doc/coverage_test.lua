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

test("compute: the metamethods a user relies on count as documented items and functions (D36)", function()
  local m = {
    modules = { {
      name = "a",
      kind = "table",
      doc = "A.",
      functions = {},
      values = {},
      metamethods = {
        { name = "__tostring", path = "a.__tostring", doc = "S.\n\n```lua\n```" },
        { name = "__add", path = "a.__add", doc = "" },
        { name = "__index", path = "a.__index", doc = "" },
        { name = "__gc", path = "a.__gc", doc = "" },
        { name = "__eq", path = "a.__eq", doc = "", private = true },
      },
    } },
    types = { {
      name = "T",
      module = "a",
      doc = "T.",
      methods = {},
      fields = {},
      metamethods = {
        { name = "__call", path = "T.__call", doc = "C." },
        { name = "__mode", path = "T.__mode", doc = "" },
        { name = "__lt", path = "T.__lt", doc = "L.", from = "P" },
      },
    } },
  }
  local rows = coverage.compute(m)
  test.eq(rows[1], { name = "a", items = 5, documented = 4, functions = 3, examples = 1 })
end)

test("compute: a callback of an options type is an option, a function field of another type is a function", function()
  local m = {
    modules = { { name = "a", kind = "table", doc = "A.", functions = {}, values = {} } },
    types = {
      {
        name = "a.run_options",
        module = "a",
        doc = "O.",
        fields = {},
        methods = { { name = "on_done", path = "a.run_options.on_done", kind = "function", field = true, doc = "D." } },
      },
      {
        name = "a.codec",
        module = "a",
        doc = "C.",
        fields = {},
        methods = { { name = "encode", path = "a.codec.encode", kind = "function", field = true, doc = "E." } },
      },
    },
  }
  local rows = coverage.compute(m)
  test.eq(rows[1], { name = "a", items = 5, documented = 5, functions = 1, examples = 0 })
end)

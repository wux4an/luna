-- How the REPL shows results (src/cmd/repl/show.lua): a documented function with its signature and summary.
local test = require("@std.test")
local show = require("luna.cmd.repl.show")

local docs = {
  get = function(_, name)
    if name == "@std.fs.read" then return { kind = "function", sig = "(path, opts?)", summary = "Reads a file." } end
    if name == "@std.fs" then return { kind = "module", summary = "Files." } end
  end,
}

test("a function the model knows is shown as its signature, with its summary", function()
  local result = { values = { { text = "function: 0x1", name = "@std.fs.read" } } }
  test.eq(show.values(result, { docs = docs }), "function: @std.fs.read(path, opts?)   Reads a file.")
end)

test("a function without an entry keeps its address, and so does anything else", function()
  test.eq(show.values({ values = { { text = "function: 0x1", name = "other.f" } } }, { docs = docs }), "function: 0x1")
  test.eq(show.values({ values = { { text = "function: 0x1" } } }, { docs = docs }), "function: 0x1")
  test.eq(show.values({ values = { { text = "{}", name = "@std.fs" } } }, { docs = docs }), "{}")
  test.eq(show.values({ values = { { text = "function: 0x1", name = "@std.fs.read" } } }), "function: 0x1")
end)

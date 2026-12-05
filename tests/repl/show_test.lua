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

test.describe("failures", function()
  test("control characters in a message are shown as text, a line break and a tab stay", function()
    local text = show.failure("\27[2Jboom\ta\nb\127\1", "runtime", "x")
    test.ok(not text:find("[%z\1-\8\11-\31\127]"), (text:gsub("\27", "<ESC>")))
    test.ok(text:find("\\x1B[2Jboom", 1, true), text)
    test.ok(text:find("a\nb", 1, true), text)
  end)

  test("an error without a message says so", function()
    test.ok(show.failure(nil, "runtime", "error(nil)"):find("(error without a message)", 1, true))
  end)

  test("a message with C1 controls is escaped too", function()
    local text = show.failure("a\194\155b", "runtime", "x")
    test.ok(not text:find("\194\155", 1, true), text)
  end)

  test("the box's own frames are cut wherever they are in the traceback", function()
    local message = "repl:1: boom\nstack traceback:\n\t[C]: in function 'error'\n"
      .. "\trepl.agent:87: in function 'require'\n\trepl:1: in main chunk\n"
      .. "\trepl.agent:210: in function 'run'\n\tstd/sandbox/internal/boot.lua:1: in function <x>\n\t[C]: ?"
    local text = show.failure(message, "runtime", "require('x')")
    test.ok(text:find("repl:1: in main chunk", 1, true), text)
    test.ok(not text:find("repl.agent", 1, true), text)
    test.ok(not text:find("boot", 1, true), text)
  end)
end)

-- The agent that runs inside the REPL's box (src/cmd/repl/agent.lua): the names completion reads, and
-- what an entry leaves in the session.
local sandbox = require("@std.sandbox")
local test = require("@std.test")
local agent = require("luna.cmd.repl.agent")

local function new()
  local box = assert(sandbox.new())
  return box, assert(agent.load(box))
end

local function names(list)
  local out = {}
  for _, item in ipairs(list) do out[#out + 1] = item.name end
  return out
end

local function has(list, name)
  for _, item in ipairs(list) do
    if item.name == name then return item end
  end
end

test("names of the session: locals and globals, sorted, with their kinds", function()
  local box, api = new()
  api.run("answer = 42", {}, {})
  api.run("mine = 1", { "mine" }, {})
  local list = api.names({})
  test.eq(has(list, "answer").kind, "number")
  test.eq(has(list, "mine").kind, "number")
  test.ok(has(list, "print"), "the base functions are there")
  local sorted = names(list)
  local copy = { unpack(sorted) }
  table.sort(copy)
  test.eq(sorted, copy)
  box:close()
end)

test("names of a table's fields, and of a string's methods", function()
  local box, api = new()
  api.run("t = {alpha = 1, beta = function() end}", {}, {})
  test.eq(names(api.names({ "t" })), { "alpha", "beta" })
  test.ok(has(api.names({ "t" }), "beta").kind == "function")
  test.ok(has(api.names({ "string" }), "format"))
  api.run("s = 'text'", {}, {})
  test.ok(has(api.names({ "s" }), "upper"))
  box:close()
end)

test("names follow __index when it is a table, and call nothing", function()
  local box, api = new()
  api.run([[
    called = 0
    base = {inherited = 1}
    obj = setmetatable({own = 2}, {__index = base})
    lazy = setmetatable({}, {__index = function(_, k) called = called + 1 return 1 end})
    nasty = setmetatable({}, {__pairs = function() called = called + 1 end})
  ]], {}, {})
  test.eq(names(api.names({ "obj" })), { "inherited", "own" })
  test.eq(names(api.names({ "lazy" })), {})
  test.eq(names(api.names({ "nasty" })), {})
  test.eq(box:get("called"), 0)
  box:close()
end)

test("names of something that has none, or that does not exist", function()
  local box, api = new()
  api.run("n = 5", {}, {})
  test.eq(api.names({ "n" }), {})
  test.eq(api.names({ "nothing", "here" }), {})
  box:close()
end)

test("locals are seen by later entries and by no loaded code", function()
  local box, api = new()
  api.run("a = 1", { "a" }, {})
  test.eq(api.run("return a + 1", {}, { expression = false }).values[1].text, "2")
  test.eq(box:run("return a"), nil)
  local f = assert(box:load("return a"))
  test.eq(f(), nil)
  box:close()
end)

test("_ and _1.. are set by an entry with values, and cleared when fewer come", function()
  local box, api = new()
  api.run("return 1, 2, 3", {}, {})
  test.eq(box:run("return _, _1, _2, _3"), 1)
  api.run("return 'x'", {}, {})
  test.eq({ box:run("return _, _1, _2, _3") }, { "x", "x", nil, nil })
  box:close()
end)

test("a function result is its tostring; a record list has rows", function()
  local box, api = new()
  local r = api.run("return print", {}, {})
  test.ok(r.values[1].text:find("^function: "), r.values[1].text)
  local rows = api.run("return {{a = 1, b = 'x'}, {a = 2, b = 'y'}}", {}, {}).values[1].rows
  test.eq(rows, { { "a", "b" }, { "1", "x" }, { "2", "y" } })
  local mixed = api.run("return {{a = 1}, {a = {}}}", {}, {}).values[1].rows
  test.eq(mixed, nil)
  box:close()
end)

test("control characters in a cell of a table are not passed on", function()
  local box, api = new()
  local rows = api.run("return {{a = '\\27[31m'}, {a = 'x'}}", {}, {}).values[1].rows
  test.eq(rows[2][1], "\\x1B[31m")
  box:close()
end)

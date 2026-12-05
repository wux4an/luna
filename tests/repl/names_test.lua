-- The REPL's completion outside the box (src/cmd/repl/names.lua): what the cursor is in, the candidates, the
-- modules found on disk, and the documentation index.
local fs = require("@std.fs")
local sandbox = require("@std.sandbox")
local test = require("@std.test")
local agent = require("luna.cmd.repl.agent")
local names = require("luna.cmd.repl.names")

-- The context of `text` with the cursor at the end, or before a `|`.
local function context(text)
  local at = text:find("|", 1, true)
  if at then text = text:sub(1, at - 1) .. text:sub(at + 1) end
  return names.context(text, at or #text + 1)
end

local function listed(result)
  local out = {}
  for _, item in ipairs(result.items) do out[#out + 1] = item.name end
  return out
end

test.describe("the context of the cursor", function()
  test("a name, the fields of a path, the methods of a path", function()
    test.eq(context("pri"), { kind = "path", path = {}, partial = "pri", start = 1 })
    test.eq(context("x = string.fo"), { kind = "path", path = { "string" }, sep = ".", partial = "fo", start = 12 })
    test.eq(context("a.b.c:"), { kind = "path", path = { "a", "b", "c" }, sep = ":", partial = "", start = 7 })
    test.eq(context("a.b:me").path, { "a", "b" })
  end)

  test("the text after the cursor is not part of it", function()
    test.eq(context("string.fo|rmat").partial, "fo")
  end)

  test("nothing to complete: empty, inside a string or a comment, a number, a call's result, a concatenation", function()
    test.eq(context(""), nil)
    test.eq(context("x = "), nil)
    test.eq(context("'abc"), nil)
    test.eq(context("-- comment"), nil)
    test.eq(context("x = 1."), nil)
    test.eq(context("f().x"), nil)
    test.eq(context("a[1].x"), nil)
    test.eq(context("a .. b"), { kind = "path", path = {}, partial = "b", start = 6 })
    test.eq(context("a.."), nil)
  end)

  test("the string of a require", function()
    test.eq(context('require("@std.h'), { kind = "require", prefix = "@std.h", start = 10 })
    test.eq(context("local x = require 'gre"), { kind = "require", prefix = "gre", start = 20 })
    test.eq(context('require("'), { kind = "require", prefix = "", start = 10 })
    test.eq(context('print("@std.h'), nil)
  end)
end)

test.describe("the call the cursor is inside of", function()
  test("its path and the argument", function()
    test.eq(names.call("fs.read(", 9), { path = { "fs", "read" }, argument = 1 })
    test.eq(names.call("fs.read(p, ", 12), { path = { "fs", "read" }, argument = 2 })
    test.eq(names.call("print(fs.read(a, b", 19), { path = { "fs", "read" }, argument = 2 })
  end)

  test("nothing outside a call, after it closed, in a table or a string", function()
    test.eq(names.call("fs.read", 8), nil)
    test.eq(names.call("fs.read(a)", 11), nil)
    test.eq(names.call("fs.read({a, ", 13), nil)
    test.eq(names.call("fs.read('(', ", 14).path, { "fs", "read" })
    test.eq(names.call("if (", 5), nil)
  end)

  test("an inner call of a method is its own", function()
    test.eq(names.call("x:y(f(", 7), { path = { "f" }, argument = 1 })
  end)
end)

test.describe("modules on disk", function()
  test("@std's modules, with submodules and without internal parts", function()
    local list = names.std_modules()
    local set = {}
    for _, name in ipairs(list) do set[name] = true end
    test.ok(set["@std.fs"] and set["@std.http"] and set["@std.http.server"], "fs, http and http.server")
    test.ok(not set["@std.http.internal.h2"], "no internal parts")
  end)

  test("a project's modules, by the directories of package.path", function()
    local dir = assert(fs.realpath(assert(fs.temp_dir())))
    assert(fs.write(dir .. "/src/greet.lua", "return {}", { parents = true }))
    assert(fs.write(dir .. "/src/util/text.lua", "return {}", { parents = true }))
    assert(fs.write(dir .. "/src/lib/more.lua", "return {}", { parents = true }))
    assert(fs.write(dir .. "/src/.hidden/x.lua", "return {}", { parents = true }))
    local path = dir .. "/src/?.lua;" .. dir .. "/src/lib/?.lua"
    test.eq(names.project_modules(path), { "greet", "lib.more", "more", "util.text" })
    local _ = fs.remove(dir, { recursive = true })
  end)

  test("require strings: @std's names, std.'s when asked for, the project's", function()
    local found = names.require_items("@std.js")
    test.eq(found[1], { name = "@std.json", kind = "module" })
    test.eq(#found, 1)
    local alias = names.require_items("std.js")
    test.eq(alias[1].name, "std.json")
    local all = names.require_items("@")
    test.ok(#all > 50)
    test.eq(names.require_items("@std.", { "gen.mod" })[1].kind, "module")
    test.eq(names.require_items("gen", { "gen.mod" }), { { name = "gen.mod", kind = "module" } })
  end)
end)

local function new_box()
  local box = assert(sandbox.new())
  return box, assert(agent.load(box))
end

test.describe("candidates", function()
  test("the session's names with the keywords, by prefix", function()
    local box, api = new_box()
    api.run("mine = 1", {}, {})
    api.run("mind = 2", { "mind" }, {})
    local result = names.complete("min", 4, { api = api })
    test.eq(listed(result), { "mind", "mine" })
    test.eq(result.start, 1)
    test.eq(listed(names.complete("whi", 4, { api = api })), { "while" })
    box:close()
  end)

  test("the fields of a value and, with ':', only functions", function()
    local box, api = new_box()
    api.run("t = {alpha = 1, apply = function() end}", {}, {})
    test.eq(listed(names.complete("t.a", 4, { api = api })), { "alpha", "apply" })
    test.eq(listed(names.complete("t:a", 4, { api = api })), { "apply" })
    test.eq(listed(names.complete("t.", 3, { api = api })), { "alpha", "apply" })
    box:close()
  end)

  test("documentation gives the kind, summary and signature of a module's names", function()
    local box, api = new_box()
    api.run("fs = require('@std.fs')", { "fs" }, {})
    local docs = names.docs({ spawn = function() end })
    docs.index.std = { ["@std.fs.read"] = { kind = "function", summary = "Reads a file.", sig = "(path)" } }
    local result = names.complete("fs.rea", 7, { api = api, docs = docs })
    local read
    for _, item in ipairs(result.items) do
      if item.name == "read" then read = item end
    end
    test.eq(read, { name = "read", kind = "function", summary = "Reads a file.", sig = "(path)" })
    test.ok(#result.items > 1, "the others have no entry, and keep their runtime kind")
    local hint = names.hint("fs.read(", 9, { api = api, docs = docs })
    test.eq(hint, { key = "@std.fs.read", sig = "(path)", summary = "Reads a file.", argument = 1 })
    test.eq(names.hint("fs.write(", 10, { api = api, docs = docs }), nil)
    box:close()
  end)

  test("common prefix", function()
    test.eq(names.common({ { name = "string.rep" }, { name = "string.reverse" } }), "string.re")
    test.eq(names.common({ { name = "a" } }), "a")
    test.eq(names.common({}), "")
    test.eq(names.common({ { name = "né" }, { name = "nè" } }), "n")
  end)
end)

test.describe("the documentation index", function()
  test("modules, functions with their parameters, values and types", function()
    local model = {
      modules = {
        {
          name = "greet",
          summary = "Greets.",
          functions = {
            {
              path = "greet.hello",
              kind = "function",
              summary = "Says hello.",
              signature = { params = { { name = "who" }, { name = "loud", optional = true } } },
            },
          },
          values = { { path = "greet.VERSION", kind = "value", summary = "The version." } },
        },
      },
      types = {
        {
          name = "greet.Options",
          summary = "Options.",
          fields = { { path = "greet.Options.loud", kind = "field", summary = "Shout." } },
          methods = {},
        },
      },
    }
    local index = names.index(model)
    test.eq(index["greet"], { kind = "module", summary = "Greets." })
    test.eq(index["greet.hello"], { kind = "function", summary = "Says hello.", sig = "(who, loud?)" })
    test.eq(index["greet.VERSION"].kind, "value")
    test.eq(index["greet.Options"].kind, "type")
    test.eq(index["greet.Options.loud"].summary, "Shout.")
  end)

  test("aliases of @std are the same entry; a project's wins over @std's", function()
    local docs = names.docs({ spawn = function() end })
    docs.index.std = { ["@std.fs.read"] = { kind = "function", summary = "std" } }
    test.eq(docs:get("std.fs.read").summary, "std")
    docs.index.project = { ["@std.fs.read"] = { kind = "function", summary = "mine" } }
    test.eq(docs:get("@std.fs.read").summary, "mine")
    test.eq(docs:get("nothing"), nil)
  end)

  test("a child's file is read when the child is done, never before", function()
    local state = { running = true }
    local docs = names.docs({
      spawn = function(_, out)
        state.out = out
        return { running = function() return state.running end, kill = function() end, wait = function() end }
      end,
    })
    docs:start("std")
    test.ok(docs:pending())
    test.eq(docs:poll(), false)
    assert(fs.write(state.out, '{"@std.x": {"kind": "module"}}'))
    state.running = false
    test.eq(docs:poll(), true)
    test.ok(not docs:pending())
    test.eq(docs:get("@std.x").kind, "module")
    docs:close()
  end)

  test("a real child builds @std's index", function()
    local docs = names.docs()
    test.ok(docs:wait("std", 120), "the index of @std")
    test.eq(docs:get("@std.fs.read").kind, "function")
    test.ok(docs:get("@std.fs.read").sig:find("^%(path"), "its parameters")
    test.ok(docs:get("@std.fs").summary ~= nil)
    docs:close()
  end)
end)

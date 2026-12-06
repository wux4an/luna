-- luna.cmd.deps.resolve: one version per package (internals/specs/dependencies.md),
-- against a source made of tables.
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local test = require("@std.test")
local req = require("luna.cmd.deps.req")
local resolve = require("luna.cmd.deps.resolve")

local function git(value) return assert(req.parse(value)) end

local A, B, C, X = "github.com/a/a", "github.com/a/b", "github.com/a/c", "github.com/a/x"

-- A source: universe[name] = {version -> {requires = {{name, "text" | {commit = ...}}}, commit}}.
local function source(universe, calls)
  calls = calls or {}
  local function dependencies(name, version)
    local out = {}
    for _, d in ipairs(universe[name][version].requires or {}) do
      out[#out + 1] = { name = d[1], requirement = git(d[2]) }
    end
    return out
  end
  return {
    versions = function(name)
      calls[#calls + 1] = "versions " .. name
      if not universe[name] then return nil, name .. ": not found", "E1210" end
      local list = {}
      for version, info in pairs(universe[name]) do list[#list + 1] = { version = version, commit = info.commit } end
      return list
    end,
    requires = function(name, candidate)
      calls[#calls + 1] = "requires " .. name .. " " .. candidate.version
      return dependencies(name, candidate.version)
    end,
    commit = function(name, prefix)
      for version, info in pairs(universe[name] or {}) do
        if info.commit and info.commit:sub(1, #prefix) == prefix then return { version = version, commit = info.commit } end
      end
      return nil, name .. ": no commit " .. prefix, "E1210"
    end,
  }
end

local function versions(graph)
  local out = {}
  for _, name in ipairs(graph.order) do out[name] = graph.packages[name].version end
  return out
end

test("the highest tag that satisfies the requirement: its caret, no pre-releases", function()
  local universe = { [A] = { ["v1.0.0"] = {}, ["v1.5.0"] = {}, ["v1.10.0"] = {}, ["v1.11.0-rc.1"] = {}, ["v2.0.0"] = {} } }
  local graph = assert(resolve.run({ roots = { [A] = git("v1.0.0") }, source = source(universe) }))
  test.eq(versions(graph), { [A] = "v1.10.0" })
  test.eq(graph.packages[A].wanted_by, { "Luna.toml" })
end)

test("a pre-release is chosen when the requirement names one", function()
  local universe = { [X] = { ["v1.2.0"] = {}, ["v1.4.1"] = {}, ["v1.5.0-rc.1"] = {}, ["v2.0.0"] = {} } }
  local graph = assert(resolve.run({ roots = { [X] = git("v1.5.0-rc.1") }, source = source(universe) }))
  test.eq(versions(graph), { [X] = "v1.5.0-rc.1" })
end)

test("a locked version that still satisfies is kept, with no questions to the source", function()
  local universe = { [A] = { ["v1.0.0"] = {}, ["v1.5.0"] = {} } }
  local calls = {}
  local lock = { [A] = { version = "v1.0.0", requires = {} } }
  local graph = assert(resolve.run({ roots = { [A] = git("v1.0.0") }, lock = lock, source = source(universe, calls) }))
  test.eq(versions(graph), { [A] = "v1.0.0" })
  test.eq(graph.packages[A].locked, true)
  test.eq(calls, {})
end)

test("unlocked, or no longer satisfying, it moves", function()
  local universe = { [A] = { ["v1.0.0"] = {}, ["v1.5.0"] = {}, ["v2.1.0"] = {} } }
  local lock = { [A] = { version = "v1.0.0", requires = {} } }
  local graph = assert(resolve.run({
    roots = { [A] = git("v1.0.0") },
    lock = lock,
    unlock = { [A] = true },
    source = source(universe),
  }))
  test.eq(versions(graph), { [A] = "v1.5.0" })
  graph = assert(resolve.run({ roots = { [A] = git("v2.0.0") }, lock = lock, source = source(universe) }))
  test.eq(versions(graph), { [A] = "v2.1.0" })
end)

test("indirect dependencies, and the requirements of both parents together", function()
  local universe = {
    [A] = { ["v1.0.0"] = { requires = { { C, "v1.1.0" } } } },
    [B] = { ["v1.0.0"] = { requires = { { C, "v1.5.0" } } } },
    [C] = { ["v1.0.0"] = {}, ["v1.1.0"] = {}, ["v1.9.0"] = {}, ["v2.5.0"] = {} },
  }
  local graph = assert(resolve.run({ roots = { [A] = git("v1.0.0"), [B] = git("v1.0.0") }, source = source(universe) }))
  test.eq(versions(graph), { [A] = "v1.0.0", [B] = "v1.0.0", [C] = "v1.9.0" })
  test.eq(graph.packages[C].wanted_by, { A, B })
end)

test("a later requirement moves a choice already made", function()
  local universe = {
    [A] = { ["v1.0.0"] = { requires = { { C, "v1.0.0" } } } },
    [B] = { ["v1.0.0"] = { requires = { { C, { commit = "aaaaaaa" } } } } },
    [C] = { ["v1.0.0"] = { commit = "aaaaaaa1111" }, ["v1.9.0"] = { commit = "bbbbbbb2222" } },
  }
  -- a comes first: c is chosen as v1.9.0, then b asks for the commit of v1.0.0
  local graph = assert(resolve.run({ roots = { [A] = git("v1.0.0"), [B] = git("v1.0.0") }, source = source(universe) }))
  test.eq(graph.packages[C].version, "v1.0.0")
end)

test("a package nothing reaches any more is not in the graph", function()
  local old = "github.com/a/old"
  local universe = {
    [A] = { ["v1.0.0"] = {}, ["v1.1.0"] = { requires = { { old, "v1.0.0" } } } },
    [old] = { ["v1.0.0"] = {} },
  }
  local lock = {
    [A] = { version = "v1.1.0", requires = { { name = old, requirement = git("v1.0.0") } } },
    [old] = { version = "v1.0.0", requires = {} },
  }
  local graph = assert(resolve.run({ roots = { [A] = git("v1.0.0") }, lock = lock, source = source(universe) }))
  test.eq(versions(graph), { [A] = "v1.1.0", [old] = "v1.0.0" }, "the lock's a v1.1.0 still satisfies, and it needs old")
  graph = assert(resolve.run({
    roots = { [A] = git("v1.0.0") },
    lock = { [A] = { version = "v1.0.0", requires = {} }, [old] = lock[old] },
    source = source(universe),
  }))
  test.eq(versions(graph), { [A] = "v1.0.0" })
end)

test("no version satisfies every requirement: E1204 with who wants what", function()
  local universe = {
    [A] = { ["v1.0.0"] = { requires = { { C, "v2.0.0" } } } },
    [C] = { ["v1.0.0"] = {}, ["v2.0.0"] = {} },
  }
  local graph, message, code = resolve.run({
    roots = { [A] = git("v1.0.0"), [C] = git("v1.0.0") }, source = source(universe) })
  test.eq({ graph, code }, { nil, "E1204" })
  test.ok(message:find(C, 1, true), message)
  test.ok(message:find("Luna.toml wants ^1.0.0", 1, true), message)
  test.ok(message:find(A .. " wants ^2.0.0", 1, true), message)
end)

test("one requirement that nothing satisfies is E1210, with what exists", function()
  local universe = { [A] = { ["v1.0.0"] = {}, ["v1.1.0"] = {} } }
  local _, message, code = resolve.run({ roots = { [A] = git("v3.0.0") }, source = source(universe) })
  test.eq(code, "E1210")
  test.ok(message:find("v1.0.0, v1.1.0", 1, true), message)
  local _, _, missing = resolve.run({ roots = { ["github.com/a/zz"] = git("v3.0.0") }, source = source(universe) })
  test.eq(missing, "E1210", "the source's own error comes through")
end)

test("a commit requirement", function()
  local universe = { [X] = { ["v1.0.0"] = { commit = "aaaaaaaa1111" }, ["main"] = { commit = "bbbbbbbb2222" } } }
  local graph = assert(resolve.run({ roots = { [X] = git({ commit = "bbbbbbb" }) }, source = source(universe) }))
  test.eq(graph.packages[X].commit, "bbbbbbbb2222")
  local _, _, code = resolve.run({ roots = { [X] = git({ commit = "ccccccc" }) }, source = source(universe) })
  test.eq(code, "E1210")
end)

test("modules: a name given twice, or one of the project's or @std's", function()
  local graph = { order = { A, B }, packages = {} }
  test.eq((resolve.clashes(graph, { [A] = { "x", "y" }, [B] = { "z" } })), true)
  local ok, message, code = resolve.clashes(graph, { [A] = { "x" }, [B] = { "x" } })
  test.eq({ ok, code }, { nil, "E1205" })
  test.ok(message:find(A, 1, true) and message:find(B, 1, true), message)
  _, message, code = resolve.clashes(graph, { [A] = { "util" } }, { util = "the project" })
  test.eq(code, "E1205")
  test.ok(message:find("the project", 1, true), message)
  _, _, code = resolve.clashes(graph, { [B] = { "std.fs" } })
  test.eq(code, "E1205")
end)

test("luna's own names are not a dependency's either", function()
  local graph = { order = { A }, packages = {} }
  local _, _, code = resolve.clashes(graph, { [A] = { "luna.cmd" } })
  test.eq(code, "E1205")
end)

test("a resolution has a limit on packages: E1213 (review hardening)", function()
  -- every package names the next, for ever
  local function chain(n) return ("github.com/a/p%d"):format(n) end
  local source = {
    versions = function() return { { version = "v1.0.0" } } end,
    requires = function(name)
      local n = tonumber(name:match("(%d+)$"))
      return { { name = chain(n + 1), requirement = git("v1.0.0") } }
    end,
    commit = function() return nil, "no", "E1210" end,
  }
  local graph, message, code = resolve.run({ roots = { [chain(1)] = git("v1.0.0") }, source = source })
  test.eq({ graph, code }, { nil, "E1213" }, message)
end)

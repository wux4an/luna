-- The test driver's logic (tests/run.lua): suites, selections and the map from
-- a changed path to the suites it can affect. Pure functions, so a test can
-- check them; the port of what tests/run.sh did.

local suites = {}

suites.ALL = { "compiler", "tools", "run", "test", "watch", "build", "project", "deps", "luals", "lint", "fmt", "lsp",
  "doc", "repl", "bridge", "std", "cross" }
suites.QUICK = { "compiler", "tools", "run", "test", "watch", "build", "project", "deps", "luals", "lint", "fmt", "lsp",
  "doc", "repl", "bridge", "std" }

suites.DESCRIPTIONS = {
  compiler = "luna cc / c++: C, C++, assembly, multi-file, cross (tests/compiler/smoke.sh)",
  tools = "drop-in tools, compiler-rt runtimes, --help (tests/compiler/tools.sh)",
  run = "luna run, the std.x alias, @std.test output, @std.cc (tests/run/)",
  test = "luna test (tests/test/)",
  watch = "luna run --watch, luna test --watch (tests/watch/)",
  build = "luna build: pipeline unit tests and integration (tests/build/)",
  project = "Luna.toml, luna init, luna task, project builds, reproducibility (tests/project/)",
  deps = "luna add, Luna.lock, dependencies in run, test and build (tests/deps/)",
  luals = "LuaLS as luna compiles and installs it (tests/luals/)",
  lint = "error codes and luna lint (tests/lint/)",
  fmt = "luna fmt (tests/fmt/)",
  lsp = "luna lsp, driven by an LSP client (tests/lsp/)",
  doc = "luna doc: the model, the outputs, doctests (tests/doc/)",
  repl = "luna -e, luna - and the REPL (tests/repl/)",
  bridge = "luna bridge: wire, host, SDK, packages, bundle (tests/bridge/)",
  std = "@std modules with luna test, then as linux/amd64 binaries (tests/std/)",
  cross = "@std modules as linux/arm64 and linux/rv64 binaries, under qemu",
}

local function is_suite(name)
  for _, suite in ipairs(suites.ALL) do
    if suite == name then return true end
  end
  return false
end

-- A shell `case` pattern: `*` matches anything, `/` included.
local function matches(pattern, path)
  local lua = "^" .. pattern:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", ".*") .. "$"
  return path:match(lua) ~= nil
end

-- In order, the first that matches wins. A result is a list of tokens, or a
-- function of the path.
local RULES = {
  { { "docs/*", "tasks/*", "*.md", "LICENSE", ".gitignore", ".luarc.json", ".clangd", "internals/*" }, {} },
  { { "src/std/std.c", "src/std/std.h", "src/std/errors.h", "src/std/int64.h" }, { "std" } },
  { { "src/std/bridge/*", "tests/std/bridge_test.lua" }, { "std:bridge", "bridge", "luals" } },
  { { "src/std/*/*" }, function(path)
    return { "std:" .. path:sub(#"src/std/" + 1):match("^[^/]*"), "luals" } -- also LuaLS's library
  end },
  { { "tests/std/*_test.lua", "tests/std/*_data/*", "tests/std/*_cases.lua" }, function(path)
    return { "std:" .. path:sub(#"tests/std/" + 1):match("^[^_]*") }
  end },
  { { "tests/std/*" }, { "std" } },
  { { "src/runtime/*", "src/core/*", "src/cmd/build/*" }, { "run", "build", "project", "std" } },
  { { "src/cmd/lib/luals.lua" }, { "build", "luals", "lint", "lsp", "doc" } },
  { { "src/cmd/deps/*", "src/cmd/add/*", "src/cmd/tidy/*", "tests/deps/*" }, { "deps", "build" } },
  { { "src/cmd/diagnostics/*", "src/cmd/explain/*", "src/cmd/lint/*" }, { "build", "lint", "lsp" } },
  { { "src/cmd/fmt/*" }, { "build", "fmt", "lsp" } },
  { { "src/cmd/lsp/*" }, { "build", "lsp" } },
  { { "src/cmd/doc/*" }, { "build", "doc" } },
  { { "src/cmd/repl/*" }, { "build", "repl" } },
  { { "src/cmd/bridge/*" }, { "build", "bridge" } },
  { { "src/cmd/main.c", "src/cmd/run/run.c", "src/cmd/inline/*" }, { "tools", "run", "test", "build", "project", "repl" } },
  { { "src/cmd/*", "src/cmd/main.c" }, { "tools", "run", "test", "build", "project" } },
  { { "src/project/*" }, { "project" } },
  { { "src/backend/*", "scripts/gen0/*", "scripts/alpine.lock", "scripts/target.sh", "tests/compiler/*" },
    { "compiler", "tools" } },
  { { "tests/run/*" }, { "run" } },
  { { "tests/test/*" }, { "test" } },
  { { "tests/watch/*" }, { "watch" } },
  { { "tests/build/*", "build.lua", "scripts/lib/*", "scripts/tasks/*" }, { "build" } },
  { { "tests/project/*", "Luna.toml" }, { "project" } },
  { { "tests/luals/*", "scripts/xmake/luals.lua" }, { "luals" } },
  { { "src/luals/*" }, { "luals", "lint", "fmt", "lsp", "doc" } },
  { { "tests/lint/*" }, { "lint" } },
  { { "tests/fmt/*" }, { "fmt" } },
  { { "tests/lsp/*" }, { "lsp" } },
  { { "tests/doc/*" }, { "doc" } },
  { { "tests/repl/*" }, { "repl" } },
  { { "tests/bridge/*" }, { "bridge" } },
}

---The suites (and `std:<module>` items) a changed path can affect.
---@param path string
---@return string[] tokens `quick` for a path that can affect anything
function suites.affected(path)
  for _, rule in ipairs(RULES) do
    for _, pattern in ipairs(rule[1]) do
      if matches(pattern, path) then
        local result = rule[2]
        if type(result) == "function" then result = result(path) end
        return { unpack(result) }
      end
    end
  end
  return { "quick" } -- the build, the driver, deps: anything
end

---A selection: suites in the order of `ALL`, each with its items (`std:yaml,html`
---and `std:yaml` merge; a suite given whole beats its items).
---@class tests.selection
---@field order string[]
---@field items table<string, string[]|false> false: the whole suite
local Selection = {}
Selection.__index = Selection

---@return tests.selection
function suites.selection()
  return setmetatable({ chosen = {} }, Selection)
end

---Adds a token: a suite, `suite:item,item`, `quick` or `all`.
---@param token string
---@return boolean ok
---@return string? problem
function Selection:add(token)
  if token == "quick" or token == "all" then
    for _, suite in ipairs(token == "all" and suites.ALL or suites.QUICK) do self:add(suite) end
    return true
  end
  local suite, rest = token:match("^([^:]*):?(.*)$")
  local items = {}
  for item in rest:gmatch("[^,]+") do items[#items + 1] = item end
  if not is_suite(suite) then return false, ("unknown suite '%s' (--list shows them)"):format(suite) end
  if suite ~= "std" and suite ~= "cross" and #items > 0 then return false, ("'%s' takes no items"):format(suite) end
  local current = self.chosen[suite]
  if current == nil then
    self.chosen[suite] = #items > 0 and items or false
  elseif current and #items == 0 then
    self.chosen[suite] = false
  elseif current then
    for _, item in ipairs(items) do
      local known = false
      for _, other in ipairs(current) do known = known or other == item end
      if not known then current[#current + 1] = item end
    end
  end
  return true
end

---The plan: `{suite, items}` in the order of `ALL`.
---@return {suite: string, items: string[]}[]
function Selection:plan()
  local plan = {}
  for _, suite in ipairs(suites.ALL) do
    local items = self.chosen[suite]
    if items ~= nil then plan[#plan + 1] = { suite = suite, items = items or {} } end
  end
  return plan
end

---@param entry {suite: string, items: string[]}
---@return string label `std:yaml,html`
function suites.label(entry)
  return entry.suite .. (#entry.items > 0 and ":" .. table.concat(entry.items, ",") or "")
end

return suites

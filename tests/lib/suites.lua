-- The test driver's logic (tests/run.lua): suites, selections and the choice of what a
-- change affects: the reach maps (tests/lib/reach.lua) decide which items a changed path
-- reaches, narrow rules cover what no trace sees, and the old table of path patterns
-- (`affected`) is what an item without a map, or a path nobody reaches, falls back to
-- (internals/specs/test-selection.md). Pure functions, so a test can check them.

local suites = {}

suites.ALL = { "compiler", "tools", "run", "test", "watch", "build", "project", "deps", "luals", "lint", "fmt", "lsp",
  "doc", "repl", "bridge", "graph", "std", "cross" }
suites.QUICK = { "compiler", "tools", "run", "test", "watch", "build", "project", "deps", "luals", "lint", "fmt", "lsp",
  "doc", "repl", "bridge", "graph", "std" }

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
  graph = "luna graph: model, layout, views and end to end (tests/graph/)",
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
  { { "src/cmd/graph/*" }, { "build", "graph" } },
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
  { { "tests/graph/*" }, { "graph" } },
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

---------------------------------------------------------------------------------------------------
-- Items and reach (internals/specs/test-selection.md)
---------------------------------------------------------------------------------------------------

---Where each suite's items are: directories of test files (run by `luna test`) and scripts.
---A script of a suite is an item of its own (it is run, or not, as a whole).
suites.LAYOUT = {
  compiler = { scripts = { "tests/compiler/smoke.sh" } },
  tools = { scripts = { "tests/compiler/tools.sh" } },
  run = { scripts = { "tests/run/run.sh" } },
  test = { scripts = { "tests/test/run.sh" } },
  watch = { dirs = { "tests/watch" } },
  build = { dirs = { "tests/build/unit", "tests/build/script" }, scripts = { "tests/build/build.sh" } },
  project = { dirs = { "tests/project/unit" }, scripts = { "tests/project/init.sh", "tests/project/build.sh" } },
  deps = { dirs = { "tests/deps/unit", "tests/deps/e2e" } },
  luals = { dirs = { "tests/luals" } },
  lint = { dirs = { "tests/lint" } },
  fmt = { dirs = { "tests/fmt" } },
  lsp = { dirs = { "tests/lsp" } },
  doc = { dirs = { "tests/doc" } },
  repl = { dirs = { "tests/repl" } },
  bridge = { dirs = { "tests/bridge" } },
  graph = { dirs = { "tests/graph" } },
  std = { dirs = { "tests/std" } },
}

---The items of every suite but `cross` (which is only run when asked for).
---@param api {tests: fun(dir: string): string[], exists: fun(path: string): boolean}
---@return {id: string, suite: string}[]
function suites.items(api)
  local out = {}
  for _, suite in ipairs(suites.QUICK) do
    local layout = suites.LAYOUT[suite]
    for _, dir in ipairs(layout.dirs or {}) do
      for _, file in ipairs(api.tests(dir)) do out[#out + 1] = { id = file, suite = suite } end
    end
    for _, script in ipairs(layout.scripts or {}) do
      if api.exists(script) then out[#out + 1] = { id = script, suite = suite } end
    end
  end
  return out
end

---The name of an item's reach record: its path with `%` as `%25` and `/` as `%2F`, so two paths never
---share one (`luna test` gives each file's process a directory of that name inside LUNA_REACH, and
---tests/lib/env.sh's `run_item` the same). A path with a line break has none: it raises.
---@param id string
---@return string
function suites.key(id)
  if id:find("[\r\n]") then error("a test path cannot hold a line break: " .. id:gsub("[\r\n]", "?"), 2) end
  return (id:gsub("%%", "%%25"):gsub("/", "%%2F"))
end

---The scripts that run each suite (tests/run.lua passes them the chosen items): what a change to a
---file they source reaches.
suites.RUNNERS = {
  compiler = { "tests/compiler/smoke.sh" },
  tools = { "tests/compiler/tools.sh" },
  run = { "tests/run/run.sh" },
  test = { "tests/test/run.sh" },
  watch = { "tests/watch/run.sh" },
  build = { "tests/build/run.sh", "tests/build/build.sh" },
  project = { "tests/project/run.sh" },
  deps = { "tests/deps/run.sh" },
  luals = { "tests/luals/run.sh" },
  lint = { "tests/lint/run.sh" },
  fmt = { "tests/fmt/run.sh" },
  lsp = { "tests/lsp/run.sh" },
  doc = { "tests/doc/run.sh" },
  repl = { "tests/repl/run.sh" },
  bridge = { "tests/bridge/run.sh" },
  graph = { "tests/graph/run.sh" },
  std = { "tests/std/run.sh" },
  cross = { "tests/std/binaries.sh" },
}

---The @std module a test file of tests/std belongs to (`yaml_test.lua`, `http_client_test.lua`).
---@param id string
---@return string?
function suites.module(id)
  local name = id:match("^tests/std/([^/]+)_test%.lua$")
  return name and name:match("^[^_]*")
end

local function suite_index(suite)
  for i, name in ipairs(suites.ALL) do
    if name == suite then return i end
  end
  return #suites.ALL + 1
end

local function starts(text, prefix)
  return text:sub(1, #prefix) == prefix
end

local function mentions(text, markers)
  for _, marker in ipairs(markers) do
    if text:find(marker, 1, true) then return true end
  end
  return false
end

-- Documentation tests read these: @std's reference (the model of src/std, `luna doc @std`, the site)
-- and the guides (docs/<directory>/...: a test says it reads one by naming `docs/<directory>` or the file).
local STD_DOCS = { "doc @std", '"@std"', "std_source", "src/std", "lib/luna/docs" }

---Which suites the old table (`affected`) names for a path: whole suites, `std` items by module,
---or `unknown` for what it sent to `quick`.
local function old_rule(path)
  local tokens = suites.affected(path)
  local out = { suites = {}, modules = {}, unknown = false, none = #tokens == 0 }
  for _, token in ipairs(tokens) do
    local module = token:match("^std:(.+)$")
    if token == "quick" then
      out.unknown = true
    elseif module then
      out.modules[module] = true
    else
      out.suites[token] = true
    end
  end
  return out
end

local function rule_covers(rule, item)
  if rule.suites[item.suite] then return true end
  local module = item.suite == "std" and suites.module(item.id)
  return module and rule.modules[module] or false
end

-- Whole suites the narrow rules name for what no trace sees (a build file, C, a mirror).
local function narrow_suites(path)
  if path == "scripts/xmake/luals.lua" then return { "luals" } end
  if matches("scripts/gen0/*", path) or path == "scripts/alpine.lock" or path == "scripts/target.sh" then
    return { "compiler", "tools" }
  end
  if matches("scripts/*", path) or path == "xmake.lua" or path == "build.lua" then return { "build" } end
  if path == "Luna.toml" then return { "project" } end
  if matches("src/backend/*", path) then return { "compiler", "tools" } end
  if matches("src/runtime/*", path) or matches("src/core/*", path) or matches("src/cmd/*.c", path)
    or matches("src/cmd/*.h", path) or matches("src/luals/*", path) or matches("src/std/std.*", path)
    or matches("src/std/*.h", path) then
    local tokens = suites.affected(path)
    local out = {}
    for _, token in ipairs(tokens) do
      if token ~= "quick" and not token:find(":", 1, true) then out[#out + 1] = token end
    end
    if matches("src/std/std.*", path) or matches("src/std/*.h", path) then out = { "std" } end
    return out
  end
  if matches("src/cmd/doc/site/*", path) then return { "doc" } end
  -- the app definition: every command runs through it
  if path == "src/cmd/cmd.lua" then return { unpack(suites.QUICK) } end
  return {}
end

---What a set of changed paths reaches.
---@param opts {changed: string[], items: {id: string, suite: string}[], maps: table<string, string[]>, partial?: table<string, boolean>, text: fun(id: string): string?, comments_changed?: fun(path: string): boolean}
---  `maps` holds the fresh reach map of each item that has one (paths, a `dir/` entry is a whole directory);
---  `partial` names the items whose map is not the whole of what they reach (they skipped tests): the suite
---  rules choose them too;
---  `comments_changed` says whether a changed @std file changed a comment (where its docs and examples are):
---  the doc tests that read @std's docs run for those, and a change of code alone leaves them (the module's
---  own tests, LuaLS's library and the checkpoint's `luna doc @std --check` cover it)
---@return {items: {id: string, suite: string, why: string[]}[], unreached: {path: string, note: string}[]}
function suites.select(opts)
  local chosen, order, unreached = {}, {}, {}
  local sets = {}
  local partial = opts.partial or {}
  for id, paths in pairs(opts.maps) do
    local set = {}
    for _, path in ipairs(paths) do set[path] = true end
    sets[id] = set
  end
  local by_id = {}
  for _, item in ipairs(opts.items) do by_id[item.id] = item end
  local texts = {}
  local function text(id)
    if texts[id] == nil then texts[id] = opts.text(id) or false end
    return texts[id] or ""
  end

  local function choose(item, why)
    local entry = chosen[item.id]
    if not entry then
      entry = { id = item.id, suite = item.suite, why = {} }
      chosen[item.id] = entry
      order[#order + 1] = entry
    end
    for _, known in ipairs(entry.why) do
      if known == why then return end
    end
    entry.why[#entry.why + 1] = why
  end

  local function reaches(set, path)
    if set[path] then return true end
    local at = 0
    while true do
      at = path:find("/", at + 1, true)
      if not at then return false end
      if set[path:sub(1, at)] then return true end
    end
  end

  for _, path in ipairs(opts.changed) do
    local count = 0
    local function pick(item, why)
      count = count + 1
      choose(item, path .. " (" .. why .. ")")
    end

    -- A test file or script is its own.
    if by_id[path] then pick(by_id[path], "the test itself") end

    -- What the recorded runs of an item reached.
    local reached = false
    for _, item in ipairs(opts.items) do
      local set = sets[item.id]
      if set and reaches(set, path) then
        reached = true
        pick(item, "reach")
      end
    end

    -- A module's data and cases are its tests'.
    local module = path:match("^tests/std/([^/]+)_data/") or path:match("^tests/std/([^/]+)_cases%.lua$")
    if module then
      for _, item in ipairs(opts.items) do
        if item.suite == "std" and suites.module(item.id) == module:match("^[^_]*") then
          pick(item, "its test data")
        end
      end
    end

    -- Another file under tests/ that no map holds (a fixture read through @std.fs, a suite's runner):
    -- the tests that name it, else the suite's directory.
    local dir = path:match("^(tests/[^/]+/)")
    if dir and not by_id[path] and not reached and not module then
      local needles = {}
      local rest = path:sub(#dir + 1)
      local a, b = rest:match("^([^/]+)/([^/]+)")
      if a and b then needles[#needles + 1] = a .. "/" .. b end
      local named = {}
      for _, item in ipairs(opts.items) do
        if starts(item.id, dir) and #needles > 0 and mentions(text(item.id), needles) then named[#named + 1] = item end
      end
      if #named > 0 then
        for _, item in ipairs(named) do pick(item, "named by the test") end
      else
        for _, item in ipairs(opts.items) do
          if starts(item.id, dir) then pick(item, "the suite's directory") end
        end
      end
    end

    -- A file the suites' scripts source (tests/lib/env.sh, tests/<suite>/lib/...): the items whose script
    -- or runner names it.
    local sourced = path:match("^tests/lib/[^/]+%.sh$") and path:match("(lib/.*)$")
      or path:match("^tests/[^/]+/lib/.+$") and path:match("(lib/.*)$")
    if sourced then
      for _, item in ipairs(opts.items) do
        local uses = mentions(text(item.id), { sourced })
        for _, runner in ipairs(suites.RUNNERS[item.suite] or {}) do
          uses = uses or mentions(text(runner), { sourced })
        end
        if uses then pick(item, "narrow rule: a script sources it") end
      end
    end

    -- What no trace sees.
    local narrow = narrow_suites(path)
    if #narrow > 0 then
      for _, item in ipairs(opts.items) do
        for _, suite in ipairs(narrow) do
          if item.suite == suite then pick(item, "narrow rule") end
        end
      end
    end
    if matches("src/std/*/*.lua", path) then
      local docs = not opts.comments_changed or opts.comments_changed(path)
      for _, item in ipairs(opts.items) do
        if item.suite == "luals" then
          pick(item, "narrow rule: LuaLS's library")
        elseif docs and item.suite == "doc" and mentions(text(item.id), STD_DOCS) then
          pick(item, "narrow rule: a comment changed, and it reads @std's docs")
        end
      end
    end
    if matches("docs/*", path) then
      -- the doc tests that read this guide: they name its directory (docs/guides) or the file itself
      local markers = { path }
      local directory = path:match("^(docs/[^/]+)/")
      if directory then markers[#markers + 1] = directory end
      for _, item in ipairs(opts.items) do
        if item.suite == "doc" and mentions(text(item.id), markers) then pick(item, "narrow rule: reads the guides") end
      end
    end
    if matches("src/i18n/*", path) then
      for _, item in ipairs(opts.items) do
        if item.id:find("i18n_test.lua", 1, true) then pick(item, "narrow rule: the catalogs") end
      end
    end
    if path == "tests/run.lua" or matches("tests/lib/*.lua", path) then
      for _, item in ipairs(opts.items) do
        if item.id:find("selection_test.lua", 1, true) or item.id:find("test_driver_test.lua", 1, true) then
          pick(item, "narrow rule: the driver's own tests")
        end
      end
    end

    -- Items that have no map yet cannot say: the old suite rules decide for them.
    local rule = old_rule(path)
    for _, item in ipairs(opts.items) do
      if (not sets[item.id] or partial[item.id]) and rule_covers(rule, item) then
        pick(item, sets[item.id] and "partial map (it skipped tests): suite rule" or "no map yet: suite rule")
      end
    end

    -- Nobody reaches it: the old suite rules, never `quick`.
    if count == 0 then
      if rule.unknown then
        unreached[#unreached + 1] = { path = path, note = "no test reaches it and no rule knows it" }
      else
        for _, item in ipairs(opts.items) do
          if rule_covers(rule, item) then pick(item, "suite rule") end
        end
      end
    end
  end

  table.sort(order, function(a, b)
    local ia, ib = suite_index(a.suite), suite_index(b.suite)
    if ia ~= ib then return ia < ib end
    return a.id < b.id
  end)
  return { items = order, unreached = unreached }
end

---The chosen items as plan entries (`suite` and the `files` to run), in the order of the suites.
---@param result {items: {id: string, suite: string}[]}
---@return {suite: string, files: string[], items: string[]}[]
function suites.plan(result)
  local plan, at = {}, {}
  for _, item in ipairs(result.items) do
    local entry = at[item.suite]
    if not entry then
      entry = { suite = item.suite, files = {}, items = {} }
      at[item.suite] = entry
      plan[#plan + 1] = entry
    end
    entry.files[#entry.files + 1] = item.id
  end
  return plan
end

---The reasons of a chosen item, grouped by cause so that every one is shown and the list stays readable:
---`reach: a.lua, b.lua` (the paths whose recorded runs reached it), `narrow rule: ...: path`.
---@param why string[] `<path> (<cause>)`
---@return string[] lines
function suites.why_lines(why)
  local order, paths = {}, {}
  for _, reason in ipairs(why) do
    local path, cause = reason:match("^(.-) %((.*)%)$")
    path, cause = path or reason, cause or "?"
    if not paths[cause] then
      paths[cause] = {}
      order[#order + 1] = cause
    end
    table.insert(paths[cause], path)
  end
  local lines = {}
  for _, cause in ipairs(order) do lines[#lines + 1] = cause .. ": " .. table.concat(paths[cause], ", ") end
  return lines
end

---The items of a suite's log that skipped tests (`luna test` prints `  - name (skipped)` under the
---`<file> (1.23 s)` line of the file it ran): a map recorded by a run that skipped is partial, since what
---the skipped tests would have reached is not in it.
---@param log string
---@param ids string[] the items the suite ran
---@return table<string, boolean> skipped by item
---@return boolean unattributed a skip that no file's section holds (a script's own output)
function suites.skipped(log, ids)
  local known = {}
  for _, id in ipairs(ids) do known[id] = true end
  local out, current, loose = {}, nil, false
  for line in log:gmatch("[^\n]*") do
    local file = line:match("^(%S+) %(%d+%.%d+ s%)$")
    if file then
      current = file
    elseif line:match("^  %- .+ %(skipped%)$") then
      if current and known[current] then
        out[current] = true
      else
        loose = true
      end
    end
  end
  return out, loose
end

return suites

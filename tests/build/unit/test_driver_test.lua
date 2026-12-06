-- tests/lib/suites.lua: what tests/run.lua selects. The `affected` answers are
-- the ones tests/run.sh gave (captured before it was removed).
package.path = "./tests/lib/?.lua;" .. package.path
local test = require("@std.test")
local suites = require("suites")

local function affected(path) return table.concat(suites.affected(path), " ") end

test("the map from a changed path to the suites (as run.sh answered)", function()
  for path, want in pairs({
    ["docs/x.md"] = "",
    ["README.md"] = "",
    ["src/std/std.c"] = "std",
    ["src/std/errors.h"] = "std",
    ["src/std/yaml/yaml.lua"] = "std:yaml luals",
    ["src/std/yaml/native.c"] = "std:yaml luals",
    ["tests/std/yaml_test.lua"] = "std:yaml",
    ["tests/std/yaml_data/x"] = "std:yaml",
    ["tests/std/yaml_cases.lua"] = "std:yaml",
    ["tests/std/binaries.sh"] = "std",
    ["src/runtime/runtime.c"] = "run build project std",
    ["src/core/compiler.c"] = "run build project std",
    ["src/cmd/build/build.lua"] = "run build project std",
    ["src/cmd/lib/luals.lua"] = "build luals lint lsp doc",
    ["src/cmd/diagnostics/codes.lua"] = "build lint lsp",
    ["src/cmd/explain/x.lua"] = "build lint lsp",
    ["src/cmd/lint/lint.lua"] = "build lint lsp",
    ["src/cmd/fmt/fmt.lua"] = "build fmt lsp",
    ["src/cmd/lsp/lsp.lua"] = "build lsp",
    ["src/cmd/doc/doc.lua"] = "build doc",
    ["src/cmd/test/test.lua"] = "tools run test build project",
    ["src/cmd/run/run.lua"] = "tools run test build project",
    ["src/cmd/main.c"] = "tools run test build project repl",
    ["src/cmd/inline/inline.lua"] = "tools run test build project repl",
    ["src/cmd/repl/repl.lua"] = "build repl",
    ["tests/repl/run.sh"] = "repl",
    ["src/cmd/cmd.lua"] = "tools run test build project",
    ["src/backend/driver.cpp"] = "compiler tools",
    ["scripts/gen0/build.sh"] = "compiler tools",
    ["scripts/alpine.lock"] = "compiler tools",
    ["scripts/target.sh"] = "compiler tools",
    ["tests/compiler/smoke.sh"] = "compiler tools",
    ["tests/run/run.sh"] = "run",
    ["tests/test/run.sh"] = "test",
    ["tests/watch/run.sh"] = "watch",
    ["tests/build/unit/x_test.lua"] = "build",
    ["tests/project/init.sh"] = "project",
    ["tests/luals/run.sh"] = "luals",
    ["scripts/xmake/luals.lua"] = "luals",
    ["src/luals/plugin.lua"] = "luals lint fmt lsp doc",
    ["tests/lint/run.sh"] = "lint",
    ["tests/fmt/run.sh"] = "fmt",
    ["tests/lsp/run.sh"] = "lsp",
    ["tests/doc/run.sh"] = "doc",
    ["xmake.lua"] = "quick",
    ["Justfile"] = "quick",
    ["scripts/deps.lock"] = "quick",
  }) do
    test.eq(affected(path), want, path)
  end
end)

test("the new tree: build.lua, scripts/lib and the tasks are the build suite's", function()
  test.eq(affected("build.lua"), "build")
  test.eq(affected("scripts/lib/embed_lua.lua"), "build")
  test.eq(affected("scripts/tasks/prepare.lua"), "build")
  test.eq(affected("Luna.toml"), "project")
end)

local function plan(...)
  local selection = suites.selection()
  for _, token in ipairs({ ... }) do assert(selection:add(token)) end
  local out = {}
  for i, entry in ipairs(selection:plan()) do out[i] = suites.label(entry) end
  return table.concat(out, " ")
end

test("selections merge per suite and keep the order of the suites", function()
  test.eq(plan("std:yaml", "build", "std:html,yaml"), "build std:yaml,html")
  test.eq(plan("std:yaml", "std"), "std")
  test.eq(plan("std", "std:yaml"), "std")
  test.eq(plan("quick"), "compiler tools run test watch build project deps luals lint fmt lsp doc repl bridge graph std")
  test.eq(plan("all"),
    "compiler tools run test watch build project deps luals lint fmt lsp doc repl bridge graph std cross")
  test.eq(plan("cross:yaml", "doc"), "doc cross:yaml")
end)

test("a wrong selection says why", function()
  local selection = suites.selection()
  local ok, problem = selection:add("nope")
  test.ok(not ok and problem:find("unknown suite", 1, true))
  ok, problem = selection:add("build:x")
  test.ok(not ok and problem:find("takes no items", 1, true))
end)

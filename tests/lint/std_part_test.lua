-- luna lint on a part of luna's own @std (internals/specs/luna-lint.md,
-- decision 14): the types that the other modules define are known, and
-- only the part asked for is reported.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
local CACHE = os.getenv("LUNA_CACHE_DIR")
local ROOT = assert(fs.absolute("."))

-- Only where luna's own source tree is (an installed luna has none).
local in_tree = fs.is_dir(ROOT .. "/src/std/hash") and test or test.skip

local function lint(path)
  return assert(process.run({ LUNA, "lint", "--format", "short", path },
    { cwd = ROOT, env = { LUNA_CACHE_DIR = CACHE }, clear_env = true, timeout = 300 })).stdout
end

-- The reports' lines (the summary left out).
local function reports(out)
  local lines = {}
  for line in out:gmatch("[^\n]+") do
    if not line:find("^luna lint:") then lines[#lines + 1] = line end
  end
  return lines
end

local function undefined(lines)
  local found = {}
  for _, line in ipairs(lines) do
    if line:find("[L1002]", 1, true) or line:find("[L7001]", 1, true) then found[#found + 1] = line end
  end
  return found
end

in_tree("a module that uses the types of another: none is undefined", function()
  -- hash uses std.int64.value, log std.fs.file: modules it does not require.
  test.eq(undefined(reports(lint("src/std/hash"))), {})
  test.eq(undefined(reports(lint("src/std/log"))), {})
end)

in_tree("a file of @std: the same, and its own diagnostics only", function()
  local lines = reports(lint("src/std/log/log.lua"))
  test.eq(undefined(lines), {})
  for _, line in ipairs(lines) do
    test.ok(line:find("^src/std/log/log%.lua:"), line)
  end
end)

in_tree("a directory of @std reports only the files under it", function()
  for _, line in ipairs(reports(lint("src/std/hash"))) do
    test.ok(line:find("^src/std/hash/"), line)
  end
end)

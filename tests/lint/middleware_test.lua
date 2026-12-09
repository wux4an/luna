-- The linter as a middleware (internals/specs/luna-lint.md): luna build stops on
-- error-level lints and counts the warnings; a failing luna run or luna
-- test adds what the linter finds on the failing line; LUNA_LINT=off,
-- --no-lint and [lint] enabled = false turn it off.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
local CACHE = os.getenv("LUNA_CACHE_DIR")

-- (the program `luna build app.lua` writes)
local APP = "/app" .. (require("@std.env").os == "windows" and ".exe" or "")

local BAD = 'local fs = require("@std.fs")\nlocal unused = 1\nprint(fs.raed("x"))\n'

local function luna(dir, args, env)
  local cmd = { LUNA }
  for _, a in ipairs(args) do cmd[#cmd + 1] = a end
  local vars = { LUNA_CACHE_DIR = CACHE }
  for k, v in pairs(env or {}) do vars[k] = v end
  return assert(process.run(cmd, { cwd = dir, env = vars, clear_env = true, timeout = 300 }))
end

local function program(text, toml)
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/app.lua", text))
  if toml then assert(fs.write(dir .. "/Luna.toml", toml)) end
  return dir
end

test("luna build: an error-level lint stops it (E0412), warnings are counted (W0401)", function()
  local dir = program(BAD)
  local r = luna(dir, { "build", "-q", "app.lua" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("error[L1002]: Undefined field `raed`.", 1, true), r.stderr)
  test.ok(r.stderr:find("warning[W0401]: 1 lint warning(s) in the program", 1, true), r.stderr)
  test.ok(r.stderr:find("error[E0412]: 1 lint error(s) in the program", 1, true), r.stderr)
  test.ok(not fs.exists(dir .. APP))
  fs.remove(dir, { recursive = true })
end)

test("luna build: --no-lint, LUNA_LINT=off and [lint] enabled = false build it", function()
  local dir = program(BAD)
  test.eq(luna(dir, { "build", "-q", "--no-lint", "app.lua" }).code, 0)
  assert(fs.remove(dir .. APP))
  test.eq(luna(dir, { "build", "-q", "app.lua" }, { LUNA_LINT = "off" }).code, 0)
  fs.remove(dir, { recursive = true })
  dir = program(BAD, '[package]\nname = "app"\nversion = "0.1.0"\n\n[build]\nentry = "app.lua"\n\n'
    .. "[lint]\nenabled = false\n")
  local r = luna(dir, { "build", "-q" })
  test.eq(r.code, 0, r.stderr)
  fs.remove(dir, { recursive = true })
end)

-- After a failure the linter has 10 seconds, so that an error is never held up by its explanation (middleware.lua):
-- on a cold cache a slow machine (LuaLS starts in many seconds there) may not make it, and the explanation is then
-- left out, which is the design. These tests are about the explanation, so the linter's report is cached first, the
-- way `luna lint` makes it, and no deadline decides what they see.
local function warm(dir, file)
  luna(dir, { "lint", file })
end

test("luna run: the error at once, then what the linter finds on its line", function()
  local dir = program(BAD)
  warm(dir, "app.lua")
  local r = luna(dir, { "run", "app.lua" })
  test.eq(r.code, 1)
  local err = r.stderr:find("error[E0204]", 1, true)
  local help = r.stderr:find("= help: found by the linter: L1002 undefined-field: Undefined field `raed`.", 1, true)
  test.ok(err and help and err < help, r.stderr)
  test.ok(not r.stderr:find("L3001", 1, true), "only the failing line's")
  r = luna(dir, { "run", "--no-lint", "app.lua" })
  test.ok(not r.stderr:find("found by the linter", 1, true), r.stderr)
  r = luna(dir, { "run", "app.lua" }, { LUNA_LINT = "off" })
  test.ok(not r.stderr:find("found by the linter", 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

test("luna test: a failure's line explained; --no-lint keeps it out", function()
  local dir = program('local test = require("@std.test")\nlocal fs = require("@std.fs")\n'
    .. 'test("x", function() fs.raed("a") end)\n')
  assert(fs.rename(dir .. "/app.lua", dir .. "/x_test.lua"))
  warm(dir, "x_test.lua")
  local r = luna(dir, { "test", "x_test.lua" })
  test.ok(r.stdout:find("= help: found by the linter: L1002 undefined-field", 1, true), r.stdout)
  r = luna(dir, { "test", "--no-lint", "x_test.lua" })
  test.ok(not r.stdout:find("found by the linter", 1, true), r.stdout)
  fs.remove(dir, { recursive = true })
end)

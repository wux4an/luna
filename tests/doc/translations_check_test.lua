-- Translated guides in luna doc --check and luna test (internals/specs/luna-doc.md,
-- decision 39): a translation without its original is E0714, and the blocks
-- of a translation are doctests of a file of their own. The fixture is
-- fixtures/translated (translations_test.lua).
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local FIXTURE = "tests/doc/fixtures/translated"

local function luna(cwd, ...)
  return assert(process.run({ LUNA, ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

-- Every file of a directory, by its path inside it.
local function tree(dir)
  local out = {}
  for entry in fs.walk(dir) do
    if entry.type == "file" then out[entry.path:sub(#dir + 2)] = assert(fs.read(entry.path)) end
  end
  return out
end

-- A temporary directory, removed after `fn(dir)`.
local function with_dir(fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

-- A copy of the fixture in a temporary directory, with `changes` over it
-- (`{[path] = text}`, false removes a file), given to `fn(dir)`.
local function with_copy(changes, fn)
  with_dir(function(dir)
    for path, text in pairs(tree(FIXTURE)) do assert(fs.write(dir .. "/" .. path, text, { parents = true })) end
    for path, text in pairs(changes) do
      if text == false then
        assert(fs.remove(dir .. "/" .. path))
      else
        assert(fs.write(dir .. "/" .. path, text, { parents = true }))
      end
    end
    fn(dir)
  end)
end

test("a translation without its original is E0714 and names the file; nothing is built", function()
  with_copy({ ["docs/ghost.fr.md"] = "# Fantôme\n", ["docs/start/gone.es.md"] = "# Ida\n" }, function(dir)
    for _, args in ipairs({ { "doc", "-o", dir .. "/site" }, { "doc", "--check" }, { "test" } }) do
      local r = luna(dir, unpack(args))
      local text = r.stdout .. r.stderr
      test.eq(r.code, 1, table.concat(args, " ") .. "\n" .. text)
      test.ok(text:find("E0714", 1, true), text)
      test.ok(text:find("docs/ghost.fr.md", 1, true) and text:find("docs/start/gone.es.md", 1, true), text)
      test.ok(text:find("docs/ghost.md does not exist", 1, true), text)
    end
    test.ok(not fs.exists(dir .. "/site/index.html"), "no site")
  end)
end)

test("a translation into the site's own language is E0714 too", function()
  with_copy({ ["Luna.toml"] = '[package]\nname = "polyglot"\nversion = "0.1.0"\n\n[doc]\nlanguage = "es"\n' },
    function(dir)
      local r = luna(dir, "doc", "-o", dir .. "/site")
      test.eq(r.code, 1, r.stderr)
      test.ok(r.stderr:find("E0714", 1, true) and r.stderr:find("docs/start/hello.es.md", 1, true), r.stderr)
      test.ok(r.stderr:find("the original is docs/start/hello.md", 1, true), r.stderr)
    end)
end)

test("luna test and luna doc --check run the blocks of a translation as files of their own", function()
  local r = luna(FIXTURE, "test")
  test.eq(r.code, 0, r.stdout)
  for _, name in ipairs({ "doc: docs/start/hello.md (block 1)", "doc: docs/start/hello.es.md (block 1)",
    "doc: greet.hello (block 1)" }) do
    test.ok(r.stdout:find("✓ " .. name, 1, true), name .. "\n" .. r.stdout)
  end
  r = luna(FIXTURE, "doc", "--check")
  test.eq(r.code, 0, r.stdout .. r.stderr)
  test.ok(r.stdout:find("doc: docs/start/hello.es.md (block 1)", 1, true), r.stdout)
end)

test("a failing block of a translation fails at its own line; the original's is not blamed", function()
  local bad =
  "---\ntitle: Hola\n---\n\n# Hola\n\n```lua\nlocal greet = require(\"greet\")\ngreet.hello(\"Mundo\") --> \"Hola, Mundo!\"\n```\n"
  with_copy({ ["docs/start/hello.es.md"] = bad }, function(dir)
    local r = luna(dir, "doc", "--check")
    test.eq(r.code, 1, r.stdout .. r.stderr)
    test.ok(r.stdout:find("docs/start/hello.es.md:9: expected", 1, true), r.stdout)
    test.ok(r.stdout:find("✓ doc: docs/start/hello.md (block 1)", 1, true), r.stdout)
    -- --fix rewrites the translation's value, not the original's.
    r = luna(dir, "doc", "--fix")
    test.eq(r.code, 0, r.stdout .. r.stderr)
    test.ok(fs.read(dir .. "/docs/start/hello.es.md"):find('--> "Hello, Mundo!"', 1, true))
    test.eq(fs.read(dir .. "/docs/start/hello.md"), fs.read(FIXTURE .. "/docs/start/hello.md"))
  end)
end)

test("a no-run block of a translation is checked by LuaLS", function()
  local bad = "---\ntitle: Hola\n---\n\n# Hola\n\n```lua no-run\nlocal x = = 1\n```\n"
  with_copy({ ["docs/start/hello.es.md"] = bad }, function(dir)
    local r = luna(dir, "doc", "--check")
    test.eq(r.code, 1, r.stdout .. r.stderr)
    test.ok(r.stderr:find("hello.es.md:8", 1, true), r.stderr)
  end)
end)

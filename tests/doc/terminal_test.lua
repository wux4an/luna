-- `luna doc <name>` (internals/specs/luna-doc.md): one name in the terminal, the
-- project's first, then @std's; Markdown on a pipe, as here.
local env = require("@std.env")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local PROJECT = "tests/doc/fixtures/project"

local function doc(...)
  return assert(process.run({ LUNA, "doc", ... }, {
    cwd = PROJECT, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

test("a function of the project: its signature, docs, parameters and returns", function()
  local r = doc("greet.hello")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("# `greet.hello`", 1, true), r.stdout)
  test.ok(r.stdout:find('function greet.hello(name: string, lang?: "en"|"es")', 1, true), r.stdout)
  test.ok(r.stdout:find("- `name` `string` — who to greet", 1, true), r.stdout)
  test.ok(r.stdout:find("since 1.2.0", 1, true), r.stdout)
end)

test("a type: its parent, fields (inherited marked) and methods", function()
  local r = doc("User")
  test.ok(r.stdout:find("Extends `Person`", 1, true), r.stdout)
  test.ok(r.stdout:find("- `name` `string` — the person's name *(from Person)*", 1, true), r.stdout)
  test.ok(r.stdout:find("- `User:greeting` — How the user is greeted.", 1, true), r.stdout)
  test.eq(doc("User:greeting").code, 0)
end)

test("@std's names, by every name they have, with their errors", function()
  for _, name in ipairs({ "fs.read", "@std.fs.read", "std.fs.read" }) do
    local r = doc(name)
    test.eq(r.code, 0, name .. ": " .. r.stderr)
    test.ok(r.stdout:find("# `@std.fs.read`", 1, true), r.stdout)
    test.ok(r.stdout:find("## Errors", 1, true), r.stdout)
  end
end)

test("an unknown name: E0711 and the nearest name", function()
  local r = doc("greet.helo")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E0711", 1, true), r.stderr)
  test.ok(r.stderr:find("did you mean greet.hello?", 1, true), r.stderr)
end)

test("an unknown name: the nearest name comes from the models the lookup reached", function()
  local r = doc("greet.nope")
  test.eq(r.code, 1)
  test.ok(r.stderr:find("nothing is documented as greet.nope", 1, true), r.stderr)
  test.ok(not r.stderr:find("did you mean", 1, true), r.stderr)
  for name, hint in pairs({ ["@std.fs.rea"] = "@std.fs.read", ["fs.rea"] = "fs.read", ["std.fs.rea"] = "std.fs.read" }) do
    r = doc(name)
    test.eq(r.code, 1, name)
    test.ok(r.stderr:find("E0711", 1, true), r.stderr)
    test.ok(r.stderr:find("did you mean " .. hint .. "?", 1, true), r.stderr)
  end
end)

-- The lookup builds a model (a LuaLS run, or its cached report) only when it
-- reaches it, and never twice: an unknown name costs what a known one does
-- (decision 44). Counted through model.cached, which every model goes through
-- (built, or read back from the cache: decision 45).
local function builds(name)
  local model = require("luna.cmd.doc.model")
  local terminal = require("luna.cmd.doc.terminal")
  local config = require("luna.cmd.lib.config")
  local count = 0
  local original = model.cached
  model.cached = function(...)
    count = count + 1
    return original(...)
  end
  local root = assert(config.find(PROJECT))
  local project = assert(config.load(root))
  local sources = terminal.sources(name, {
    project = function() return model.build({ project = project }) end,
    std = model.std,
    std_modules = model.std_modules(),
  })
  local out = assert(io.tmpfile())
  local ok, message, code = terminal.show(name, { sources = sources, out = out })
  model.cached = original
  out:close()
  return count, #sources, ok, message, code
end

test("a name costs one model build, known or not; fs.read costs the project's and @std's", function()
  local known, unknown = builds("greet.hello"), builds("greet.nope")
  test.eq(known, 1)
  test.eq(unknown, known)
  test.eq(builds("nothing"), 1)
  local std_known = builds("@std.fs.read")
  test.eq(std_known, 1)
  test.eq((builds("@std.nope")), std_known)
  test.eq((builds("std.fs.nope")), std_known)
  -- A bare name of @std (a module of @std is its first part): project, then @std.
  test.eq(builds("fs.nope"), 2)
  test.eq(builds("fs.read"), 2)
  -- A name found in the project builds nothing else, even one @std has too.
  local _, sources = builds("greet.hello")
  test.eq(sources, 1)
end)

test("the unknown name is E0711 with the nearest name, built from the models reached", function()
  local _, _, ok, message, code = builds("greet.helo")
  test.eq(ok, nil)
  test.eq(code, "E0711")
  test.ok(message:find("did you mean greet.hello?", 1, true), message)
  _, _, ok, message, code = builds("@std.fs.rea")
  test.eq(code, "E0711")
  test.ok(message:find("did you mean @std.fs.read?", 1, true), message)
end)

-- The headings luna adds follow the language of the documentation, not luna's (luna-doc.md, decision 48).
local function doc_in(cwd, lang, ...)
  return assert(process.run({ LUNA, "doc", ... }, {
    cwd = cwd,
    clear_env = true,
    env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR"), LUNA_LANG = lang },
    timeout = 300,
  }))
end

test("@std's pages keep English headings whatever LUNA_LANG says", function()
  for _, name in ipairs({ "@std.toml", "@std.fs.read" }) do
    local es = doc_in(PROJECT, "es", name)
    local en = doc_in(PROJECT, "en", name)
    test.eq(es.code, 0, es.stderr)
    test.eq(es.stdout, en.stdout)
  end
  local r = doc_in(PROJECT, "es", "@std.toml")
  test.ok(r.stdout:find("## Functions", 1, true), r.stdout)
  test.ok(not r.stdout:find("## Funciones", 1, true), r.stdout)
  test.ok(not r.stdout:find("Tipos", 1, true), r.stdout)
  local index = doc_in(PROJECT, "es", "@std")
  test.eq(index.stdout, doc_in(PROJECT, "en", "@std").stdout)
end)

test("a project's pages are in English unless [doc] language says otherwise", function()
  local r = doc_in(PROJECT, "es", "greet")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("## Functions", 1, true), r.stdout)
  test.ok(not r.stdout:find("## Funciones", 1, true), r.stdout)
end)

test("[doc] language sets the headings luna adds, not LUNA_LANG", function()
  local spanish = "tests/doc/fixtures/spanish"
  local es = doc_in(spanish, "en", "saludos")
  test.eq(es.code, 0, es.stderr)
  test.ok(es.stdout:find("## Funciones", 1, true), es.stdout)
  test.ok(not es.stdout:find("## Functions", 1, true), es.stdout)
  local fn = doc_in(spanish, "en", "saludos.hola")
  test.ok(fn.stdout:find("Parámetros", 1, true), fn.stdout)
  test.ok(not fn.stdout:find("Parameters", 1, true), fn.stdout)
  -- luna's own messages still follow LUNA_LANG.
  local missing = doc_in(spanish, "es", "saludos.nada")
  test.eq(missing.code, 1)
  test.ok(missing.stderr:find("nada", 1, true), missing.stderr)
  test.ok(not missing.stderr:find("nothing is documented", 1, true), missing.stderr)
end)

test("the server's context is documented: c:param and the other readers, with examples, and no _ fields", function()
  local class = doc("std.http.context")
  test.eq(class.code, 0, class.stderr)
  for _, name in ipairs({ "param", "param_int", "query", "query_int", "header", "headers", "body", "json_body" }) do
    test.ok(class.stdout:find("`std.http.context:" .. name .. "`", 1, true), name)
  end
  test.ok(class.stdout:find("not API", 1, true), class.stdout)
  local param = doc("std.http.context:param")
  test.eq(param.code, 0, param.stderr)
  test.ok(param.stdout:find('c:param("name")', 1, true), param.stdout)
  test.ok(param.stdout:find("# Examples", 1, true), param.stdout)
end)

test("bench.run and a compressor's streams say what they really do", function()
  local run = doc("@std.bench.run")
  test.ok(run.stdout:find("no arguments", 1, true), run.stdout)
  test.ok(run.stdout:find("fun(n: integer)", 1, true), run.stdout)
  local stream = doc("std.compress.stream")
  test.ok(stream.stdout:find("buffers", 1, true), stream.stdout)
end)

-- luna.cmd.lib.config: Luna.toml schema, validation and root discovery
-- (internals/specs/project.md).
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local fs = require("@std.fs")
local test = require("@std.test")
local toml = require("@std.toml")
local config = require("luna.cmd.lib.config")

local FIXTURES = "tests/project/fixtures"

local function decoded(text)
  return assert(toml.decode(text))
end

local MINIMAL = '[package]\nname = "hello"\nversion = "0.1.0"\n'

local function validate(text)
  return config.validate(decoded(text))
end

test.describe("validate", function()
  test("minimal: every default", function()
    test.eq(validate(MINIMAL), {
      package = { name = "hello", version = "0.1.0", modules = "src" },
      build = { entry = "src/main.lua", output = "dist", optimize = "speed", targets = {}, allow = {} },
      test = { paths = { "tests", "src" }, timeout = 60, jobs = 0 },
      lint = { enabled = true, exclude = {}, globals = {}, levels = {} },
      bridge = { std = {}, modules = "bridge" },
      fmt = {},
      tasks = {},
      dependencies = {},
      doc = {
        output = "dist/doc",
        guides = "docs",
        fonts = "luna",
        language = "en",
        exclude = {},
        private = false,
        links = {},
        examples = { "examples", "tests" },
      },
    })
  end)

  test("[doc]: luna doc's site; paths inside the project, a colour, a language luna has", function()
    local result = assert(validate(MINIMAL .. '[doc]\ntitle = "Greeter"\nlogo = "assets/logo.svg"\n'
      .. 'accent = "#4ec9b0"\nfonts = "system"\nlanguage = "es"\n'
      .. 'source = "https://example.com/blob/main/{path}#L{line}"\n'
      .. 'links = { penlight = "https://lunarmodules.github.io/Penlight/" }\n'))
    test.eq({ result.doc.title, result.doc.accent, result.doc.fonts, result.doc.language },
      { "Greeter", "#4ec9b0", "system", "es" })
    test.eq(result.doc.links.penlight, "https://lunarmodules.github.io/Penlight/")
    for _, case in ipairs({ { 'accent = "teal"', "#rrggbb" }, { 'language = "de"', "en, es" },
      { 'output = "../out"', "relative path" }, { 'fonts = "comic"', "luna or system" },
      { "links = { x = 1 }", "a URL" } }) do
      local _, err, code = validate(MINIMAL .. "[doc]\n" .. case[1] .. "\n")
      test.ok(code == "E0603" or code == "E0606", case[1] .. ": " .. tostring(code))
      test.ok(err:find(case[2], 1, true), err)
    end
    local _, err, code = validate(MINIMAL .. "[doc]\npalette = 1\n")
    test.eq(code, "E0602")
    test.ok(err:find("palette: unknown key", 1, true), err)
    _, err, code = validate(MINIMAL .. "[doc.theme]\naccent = \"#fff\"\n\n[doc.theme.dark]\nbg = \"#000\"\n")
    test.eq(code, "E0602")
    test.ok(err:find("doc.theme.dark.bg: unknown key", 1, true), err)
  end)

  test("[fmt]: any option of luna fmt's style, checked by kind; E0602 for one it has not", function()
    local result = assert(validate(MINIMAL .. '[fmt]\nexclude = ["vendor"]\nindent_size = 4\n'
      .. 'quote_style = "single"\nalign_if_branch = true\nline_space_around_block = "keep"\n'
      .. "space_around_math_operator = false\nsort_requires = false\n"))
    test.eq(result.fmt.indent_size, 4)
    local _, err, code = validate(MINIMAL .. "[fmt]\nindent = 4\n")
    test.eq(code, "E0602")
    test.ok(err:find("indent: unknown key", 1, true), err)
    for _, case in ipairs({ { "indent_size = 0", "whole number" }, { 'quote_style = "fancy"', "double, single" },
      { 'align_if_branch = "yes"', "true or false" }, { 'line_space_around_block = "2"', "fixed(N)" },
      { "space_before_inline_comment = -1", "keep or a whole number" } }) do
      _, err, code = validate(MINIMAL .. "[fmt]\n" .. case[1] .. "\n")
      test.eq(code, "E0603", case[1])
      test.ok(err:find(case[2], 1, true), err)
    end
  end)

  test("[lint]: levels by code, name or group, checked", function()
    local result = assert(validate(MINIMAL .. '[lint]\nenabled = false\nglobals = ["love"]\n'
      .. '[lint.levels]\npedantic = "warn"\nL3001 = "allow"\nundefined-field = "deny"\n'))
    test.eq(result.lint, {
      enabled = false,
      exclude = {},
      globals = { "love" },
      levels = { pedantic = "warn", L3001 = "allow", ["undefined-field"] = "deny" },
    })
    local _, err = validate(MINIMAL .. '[lint.levels]\nunused-locals = "allow"\n')
    test.ok(err:find("unused-locals", 1, true), err)
    _, err = validate(MINIMAL .. '[lint.levels]\nstyle = "off"\n')
    test.ok(err:find("allow, warn or deny", 1, true), err)
  end)

  test("[tasks]: scripts, luna's own commands, groups, env; defaults filled in", function()
    local result = assert(validate(MINIMAL .. [[
[tasks.gen]
desc = "Generate"
script = "scripts/gen.lua"
[tasks.fmt]
luna = ["fmt", "--check"]
[tasks."db:seed"]
luna = ["run", "seed.lua"]
env = { MODE = "dev" }
[tasks.check]
depends = ["gen", "fmt"]
]]))
    test.eq(result.tasks, {
      gen = { desc = "Generate", script = "scripts/gen.lua", depends = {}, env = {} },
      fmt = { luna = { "fmt", "--check" }, depends = {}, env = {} },
      ["db:seed"] = { luna = { "run", "seed.lua" }, depends = {}, env = { MODE = "dev" } },
      check = { depends = { "gen", "fmt" }, env = {} },
    })
  end)

  test.each({
    {
      name = "unknown key",
      toml = '[tasks.a]\nscript = "a.lua"\nrun = "x"\n',
      err = "tasks.a.run: unknown key",
      code = "E0602",
    },
    { name = "not a table", toml = "[tasks]\na = 1\n", err = "tasks.a: must be a table", code = "E0603" },
    {
      name = "script not a string",
      toml = "[tasks.a]\nscript = 1\n",
      err = "tasks.a.script: must be a string",
      code = "E0603",
    },
    {
      name = "script outside",
      toml = '[tasks.a]\nscript = "../a.lua"\n',
      err = "tasks.a.script: must be a relative path",
      code = "E0606",
    },
    {
      name = "luna empty",
      toml = "[tasks.a]\nluna = []\n",
      err = "tasks.a.luna: must be a non-empty array of strings",
      code = "E0603",
    },
    {
      name = "depends not strings",
      toml = "[tasks.a]\ndepends = [1]\n",
      err = "tasks.a.depends: must be an array of strings",
      code = "E0603",
    },
    {
      name = "env not strings",
      toml = '[tasks.a]\nluna = ["fmt"]\nenv = { X = 1 }\n',
      err = "tasks.a.env: must be a table of strings",
      code = "E0603",
    },
    {
      name = "script and luna",
      toml = '[tasks.a]\nscript = "a.lua"\nluna = ["fmt"]\n',
      err = "tasks.a: script and luna cannot both be set",
      code = "E1005",
    },
    {
      name = "empty group",
      toml = '[tasks.a]\ndesc = "x"\n',
      err = "tasks.a: has nothing to run: set script, luna or depends",
      code = "E1006",
    },
    {
      name = "bad name",
      toml = '[tasks."Gen Docs"]\nluna = ["fmt"]\n',
      err = "tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)",
      code = "E1008",
    },
    {
      name = "name too long",
      toml = "[tasks." .. ("a"):rep(65) .. ']\nluna = ["fmt"]\n',
      err = ": must match [a-z0-9][a-z0-9_:-]*",
      code = "E1008",
    },
    {
      name = "depends nothing",
      toml = '[tasks.a]\ndepends = ["b"]\n',
      err = "tasks.a.depends: b is not a task",
      code = "E1003",
    },
    {
      name = "cycle",
      toml = '[tasks.a]\ndepends = ["b"]\n[tasks.b]\ndepends = ["c"]\n[tasks.c]\ndepends = ["a"]\n',
      err = "tasks.a.depends: dependency cycle: a → b → c → a",
      code = "E1002",
    },
    {
      name = "a cycle that does not start at the first task by name",
      toml = '[tasks.a]\nluna = ["fmt"]\n[tasks.b]\ndepends = ["c"]\n[tasks.c]\ndepends = ["d"]\n'
        .. '[tasks.d]\ndepends = ["c"]\n',
      err = "tasks.c.depends: dependency cycle: c → d → c",
      code = "E1002",
    },
    {
      name = "env with a NUL in a value",
      toml = '[tasks.a]\nluna = ["fmt"]\nenv = { X = "a\\u0000b" }\n',
      err = "tasks.a.env: names and values cannot contain a NUL character",
      code = "E0603",
    },
    {
      name = "env with a NUL in a name",
      toml = '[tasks.a]\nluna = ["fmt"]\n[tasks.a.env]\n"A\\u0000B" = "x"\n',
      err = "tasks.a.env: names and values cannot contain a NUL character",
      code = "E0603",
    },
    {
      name = "desc with a newline",
      toml = '[tasks.a]\nluna = ["fmt"]\ndesc = "one\\ntwo"\n',
      err = "tasks.a.desc: must be one line without control characters",
      code = "E0603",
    },
    {
      name = "desc with a terminal escape",
      toml = '[tasks.a]\nluna = ["fmt"]\ndesc = "x\\u001b[31mred"\n',
      err = "tasks.a.desc: must be one line without control characters",
      code = "E0603",
    },
    {
      name = "desc with a C1 control (a CSI on some terminals)",
      toml = '[tasks.a]\nluna = ["fmt"]\ndesc = "x\\u009b31mred"\n',
      err = "tasks.a.desc: must be one line without control characters",
      code = "E0603",
    },
    {
      name = "desc with a bidi override",
      toml = '[tasks.a]\nluna = ["fmt"]\ndesc = "build \\u202eskcab"\n',
      err = "tasks.a.desc: must be one line without control characters",
      code = "E0603",
    },
    {
      name = "desc with a bidi isolate",
      toml = '[tasks.a]\nluna = ["fmt"]\ndesc = "build \\u2066x"\n',
      err = "tasks.a.desc: must be one line without control characters",
      code = "E0603",
    },
    { name = "self cycle", toml = '[tasks.a]\ndepends = ["a"]\n', err = "dependency cycle: a → a", code = "E1002" },
  }, function(case)
    local result, err, code = validate(MINIMAL .. case.toml)
    test.eq(result, nil, case.name)
    test.ok(err:find(case.err, 1, true), err)
    test.ok(err:find("^Luna.toml: "), err)
    test.eq(code, case.code, case.name)
  end)

  test("[tasks]: a diamond is not a cycle", function()
    test.ok(validate(MINIMAL .. '[tasks.a]\nluna = ["fmt"]\n[tasks.b]\ndepends = ["a"]\n'
      .. '[tasks.c]\ndepends = ["a"]\n[tasks.d]\ndepends = ["b", "c"]\n'))
  end)

  test("every key set", function()
    local result = assert(validate(MINIMAL .. [[
description = "a tool"
[build]
entry = "app/start.lua"
output = "out/bin"
optimize = "size"
targets = ["linux/amd64", "arm64"]
[test]
paths = ["spec"]
timeout = 0
jobs = 4
]]))
    test.eq(result.package.description, "a tool")
    test.eq(result.build, {
      entry = "app/start.lua",
      output = "out/bin",
      optimize = "size",
      targets = { "linux/amd64", "arm64" },
      allow = {},
    })
    test.eq(result.test, { paths = { "spec" }, timeout = 0, jobs = 4 })
  end)

  test("[build] output may be the project's own directory, and nothing that leaves it", function()
    test.eq(validate(MINIMAL .. '[build]\noutput = "."\n').build.output, ".")
    for _, bad in ipairs({ "./x", "x/.", "..", "/" }) do
      test.ok(not validate(MINIMAL .. ("[build]\noutput = %q\n"):format(bad)), bad)
    end
  end)

  test("[build] script and allow (internals/specs/build-script.md)", function()
    test.eq(validate(MINIMAL).build.script, nil)
    test.eq(assert(validate(MINIMAL .. "[build]\nscript = false\n")).build.script, false)
    local result = assert(validate(MINIMAL .. '[build]\nscript = "tools/build.lua"\n'
      .. 'allow = ["net", "run:docker", "env:HOME", "read:/opt/sdk"]\n'))
    test.eq(result.build.script, "tools/build.lua")
    test.eq(result.build.allow, { "net", "run:docker", "env:HOME", "read:/opt/sdk" })
  end)

  test.each({
    {
      name = "script a number",
      text = "[build]\nscript = 1\n",
      err = "build.script: must be a string or false",
      code = "E0603",
    },
    {
      name = "script true",
      text = "[build]\nscript = true\n",
      err = "build.script: must be a string or false",
      code = "E0603",
    },
    {
      name = "script outside",
      text = '[build]\nscript = "../b.lua"\n',
      err = "build.script: must be a relative path",
      code = "E0606",
    },
    {
      name = "allow not an array",
      text = '[build]\nallow = "net"\n',
      err = "build.allow: must be an array of strings",
      code = "E0603",
    },
    {
      name = "allow unknown kind",
      text = '[build]\nallow = ["write"]\n',
      err = "build.allow: write: ",
      code = "E0603",
    },
    {
      name = "allow net with a value",
      text = '[build]\nallow = ["net:x"]\n',
      err = "build.allow: net:x: ",
      code = "E0603",
    },
    {
      name = "allow run without a name",
      text = '[build]\nallow = ["run:"]\n',
      err = "build.allow: run:: ",
      code = "E0603",
    },
    {
      name = "allow env with a bad name",
      text = '[build]\nallow = ["env:A=B"]\n',
      err = "build.allow: env:A=B: ",
      code = "E0603",
    },
    {
      name = "allow read not absolute",
      text = '[build]\nallow = ["read:src"]\n',
      err = "build.allow: read:src: ",
      code = "E0603",
    },
  }, function(case)
    local _, err, code = validate(MINIMAL .. case.text)
    test.ok(err and err:find(case.err, 1, true), tostring(err))
    test.eq(code, case.code)
  end)

  test("versions with pre-release and build metadata", function()
    test.ok(validate('[package]\nname = "a"\nversion = "1.0.0-rc.1+build.5"\n'))
  end)

  test.each({
    { name = "missing package", text = "", err = "package: required table" },
    { name = "missing name", text = '[package]\nversion = "1.0.0"\n', err = "package.name: required" },
    { name = "missing version", text = '[package]\nname = "a"\n', err = "package.version: required" },
    {
      name = "name with uppercase",
      text = '[package]\nname = "App"\nversion = "1.0.0"\n',
      err = "package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)",
    },
    {
      name = "name too long",
      text = '[package]\nname = "' .. ("a"):rep(65) .. '"\nversion = "1.0.0"\n',
      err = "package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)",
    },
    {
      name = "bad version",
      text = '[package]\nname = "a"\nversion = "1.0"\n',
      err = "package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)",
    },
    { name = "wrong type", text = '[package]\nname = 3\nversion = "1.0.0"\n', err = "package.name: must be a string" },
    { name = "unknown table", text = MINIMAL .. "[bulid]\n", err = "bulid: unknown table" },
    { name = "unknown key", text = MINIMAL .. "[build]\ntarge = 1\n", err = "build.targe: unknown key" },
    {
      name = "invalid optimize",
      text = MINIMAL .. '[build]\noptimize = "fast"\n',
      err = "build.optimize: must be speed, size or debug",
    },
    {
      name = "targets not an array",
      text = MINIMAL .. '[build]\ntargets = "linux/amd64"\n',
      err = "build.targets: must be an array of strings",
    },
    {
      name = "unsupported target",
      text = MINIMAL .. '[build]\ntargets = ["windows/amd64"]\n',
      err = "build.targets: windows/amd64: operating system not supported yet",
    },
    {
      name = "entry outside the root",
      text = MINIMAL .. '[build]\nentry = "../x.lua"\n',
      err = "build.entry: must be a relative path inside the project, without . or .. components",
    },
    {
      name = "absolute output",
      text = MINIMAL .. '[build]\noutput = "/tmp/x"\n',
      err = "build.output: must be a relative path inside the project, without . or .. components",
    },
    {
      name = "negative timeout",
      text = MINIMAL .. "[test]\ntimeout = -1\n",
      err = "test.timeout: must be a whole number of seconds, 0 or more",
    },
    {
      name = "fractional jobs",
      text = MINIMAL .. "[test]\njobs = 1.5\n",
      err = "test.jobs: must be a whole number, 0 or more",
    },
    {
      name = "paths with an invalid entry",
      text = MINIMAL .. '[test]\npaths = ["tests", "a/../b"]\n',
      err = "test.paths: a/../b: must be a relative path inside the project, without . or .. components",
    },
  }, function(case)
    local result, err = validate(case.text)
    test.eq(result, nil)
    test.eq(err, "Luna.toml: " .. case.err)
  end)
end)

test.describe("find and load", function()
  test("find walks up from a nested directory", function()
    local root = fs.realpath(FIXTURES .. "/app")
    test.eq(config.find(FIXTURES .. "/app/src/deep/er"), root)
    test.eq(config.find(FIXTURES .. "/app"), root)
  end)

  test("find outside any project is nil", function()
    test.eq(config.find("/"), nil)
  end)

  test("load: validated config with the root", function()
    local root = fs.realpath(FIXTURES .. "/app")
    local result = assert(config.load(root))
    test.eq(result.root, root)
    test.eq(result.package, { name = "app", version = "1.2.3", modules = "src" })
    test.eq(result.build.targets, { "linux/amd64" })
  end)

  test("load: syntax errors carry the line", function()
    local result, err = config.load(fs.realpath(FIXTURES .. "/broken"))
    test.eq(result, nil)
    test.eq(err, "Luna.toml:3: missing value")
  end)
end)

test("each problem has its code (internals/specs/luna-lint.md)", function()
  local function code_of(t)
    local _, _, code = config.validate(t)
    return code
  end
  test.eq(code_of({ package = { name = "a", version = "0.1.0" }, build = { targe = {} } }), "E0602")
  test.eq(code_of({ package = { name = "a", version = "0.1.0" }, extra = {} }), "E0602")
  test.eq(code_of({ package = { name = "A b", version = "0.1.0" } }), "E0604")
  test.eq(code_of({ package = { name = "a", version = "1.0" } }), "E0605")
  test.eq(code_of({ package = { name = "a", version = "0.1.0" }, build = { output = "../dist" } }), "E0606")
  test.eq(code_of({ package = { name = "a", version = "0.1.0" }, test = { timeout = "10s" } }), "E0603")
end)

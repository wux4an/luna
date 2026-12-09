-- `luna fmt` (internals/specs/luna-fmt.md): the project in luna's style, [fmt]
-- over it, --check, stdin, files it leaves alone, links and modes.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

-- Windows has no symbolic links, FIFOs or POSIX modes in @std.fs (internals/specs/release-pipeline.md, phase 5b, stage 3):
-- a test that needs one is skipped there, with the reason in its name.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
local CACHE = os.getenv("LUNA_CACHE_DIR")

local UGLY = "local t = {a=1,b=2}\nlocal function f ( x ) return x..'y' end\nprint (f'z')\n"
local PRETTY = 'local t = { a = 1, b = 2 }\nlocal function f(x) return x .. "y" end\nprint(f("z"))\n'
local PROJECT = '[package]\nname = "p"\nversion = "0.1.0"\n'

local function luna(dir, args, opts)
  local cmd = { LUNA }
  for _, a in ipairs(args) do cmd[#cmd + 1] = a end
  return assert(process.run(cmd, {
    cwd = dir,
    env = { LUNA_CACHE_DIR = CACHE },
    clear_env = true,
    timeout = 120,
    stdin = opts and opts.stdin,
  }))
end

local function tree(files)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  return dir
end

test("a project: every Lua file rewritten in the default style; a second run changes nothing", function()
  local dir = tree({
    ["Luna.toml"] = PROJECT,
    ["src/main.lua"] = UGLY,
    ["tests/a_test.lua"] = UGLY,
    ["build/gen.lua"] = UGLY,
    [".hidden/x.lua"] = UGLY,
    ["src/build/step.lua"] = UGLY,
  })
  local r = luna(dir .. "/src", { "fmt" })
  test.eq({ r.code, r.stdout }, { 0, "luna fmt: 3 of 3 file(s) formatted\n" })
  for _, name in ipairs({ "src/main.lua", "tests/a_test.lua", "src/build/step.lua" }) do
    test.eq(fs.read(dir .. "/" .. name), PRETTY, name)
  end
  test.eq(fs.read(dir .. "/build/gen.lua"), UGLY, "build/ at the top is left alone")
  test.eq(fs.read(dir .. "/.hidden/x.lua"), UGLY, "hidden directories too")
  test.eq(luna(dir, { "fmt" }).stdout, "luna fmt: 0 of 3 file(s) formatted\n")
  fs.remove(dir, { recursive = true })
end)

test("--check: lists what would change, rewrites nothing, exit 1 (0 when all is formatted)", function()
  local dir = tree({ ["a.lua"] = UGLY, ["b.lua"] = PRETTY })
  local r = luna(dir, { "fmt", "--check", "." })
  test.eq({ r.code, r.stdout }, { 1, "a.lua\nluna fmt: 1 of 2 file(s) would change\n" })
  test.eq(fs.read(dir .. "/a.lua"), UGLY)
  test.eq(luna(dir, { "fmt", "--check", "b.lua" }).code, 0)
  fs.remove(dir, { recursive = true })
end)

test("outside a project: without paths it fails at once (E0904); with paths, stdin or a glob's expansion it works",
  function()
    local dir = tree({ ["a.lua"] = UGLY, ["b.lua"] = PRETTY, ["sub/c.lua"] = UGLY })
    local r = luna(dir, { "fmt" })
    test.eq(r.code, 1)
    test.eq(r.stdout, "")
    test.ok(r.stderr:find("error[E0904]: no Luna.toml here or above", 1, true), r.stderr)
    test.eq(fs.read(dir .. "/a.lua"), UGLY)
    r = luna(dir, { "fmt", "--check" })
    test.ok(r.stderr:find("E0904", 1, true), r.stderr)
    r = luna(dir, { "fmt", "a.lua", "b.lua" })
    test.eq({ r.code, r.stdout }, { 0, "luna fmt: 1 of 2 file(s) formatted\n" })
    test.eq(fs.read(dir .. "/a.lua"), PRETTY)
    r = luna(dir, { "fmt", "sub/" })
    test.eq({ r.code, r.stdout }, { 0, "luna fmt: 1 of 1 file(s) formatted\n" })
    r = luna(dir, { "fmt", "-" }, { stdin = UGLY })
    test.eq({ r.code, r.stdout }, { 0, PRETTY })
    fs.remove(dir, { recursive = true })
  end)

test("-: stdin to stdout", function()
  local r = luna(".", { "fmt", "-" }, { stdin = UGLY })
  test.eq({ r.code, r.stdout }, { 0, PRETTY })
  r = luna(".", { "fmt", "-" }, { stdin = "local x = = 1\n" })
  test.eq({ r.code, r.stdout }, { 1, "local x = = 1\n" })
  test.ok(r.stderr:find("error[E0901]", 1, true), r.stderr)
end)

test("a file that does not parse is left as it is (E0901); the others are formatted; exit 1", function()
  local dir = tree({ ["a.lua"] = UGLY, ["bad.lua"] = "local x = = 1\n" })
  local r = luna(dir, { "fmt", "." })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("error[E0901]: bad.lua: does not parse", 1, true), r.stderr)
  test.eq({ fs.read(dir .. "/a.lua"), fs.read(dir .. "/bad.lua") }, { PRETTY, "local x = = 1\n" })
  fs.remove(dir, { recursive = true })
end)

test("[fmt]: options over the default, exclude; an unknown option is E0602", function()
  local dir = tree({
    ["Luna.toml"] = PROJECT .. "\n[fmt]\nindent_size = 4\nspace_around_table_field_list = false\n"
      .. 'exclude = ["vendor"]\n',
    ["src/a.lua"] = "local t = {a=1}\nif x then\n  y()\nend\n",
    ["src/vendor/v.lua"] = UGLY,
  })
  luna(dir, { "fmt" })
  test.eq(fs.read(dir .. "/src/a.lua"), "local t = {a = 1}\nif x then\n    y()\nend\n")
  test.eq(fs.read(dir .. "/src/vendor/v.lua"), UGLY)
  assert(fs.write(dir .. "/Luna.toml", PROJECT .. "\n[fmt]\nindent = 4\n"))
  local r = luna(dir, { "fmt" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("error[E0602]", 1, true) and r.stderr:find("indent: unknown key", 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

posix("a link's target is rewritten (the link stays); a file keeps its mode", "symbolic links and modes", function()
  local ext = tree({ ["x.lua"] = UGLY })
  local dir = tree({ ["a.lua"] = UGLY })
  assert(fs.chmod(dir .. "/a.lua", "750"))
  assert(fs.symlink(ext .. "/x.lua", dir .. "/x.lua"))
  luna(dir, { "fmt", "a.lua", "x.lua" })
  test.eq(assert(fs.lstat(dir .. "/x.lua")).type, "link")
  test.eq({ fs.read(ext .. "/x.lua"), fs.read(dir .. "/a.lua") }, { PRETTY, PRETTY })
  test.eq(assert(fs.stat(dir .. "/a.lua")).mode, "750")
  fs.remove(ext, { recursive = true })
  fs.remove(dir, { recursive = true })
end)

test("sort_requires: the leading requires sorted; off in [fmt]", function()
  local source = 'local json = require("@std.json")\nlocal fs = require("@std.fs")\nprint(json, fs)\n'
  local dir = tree({ ["a.lua"] = source })
  local r = luna(dir, { "fmt", "--check", "." })
  test.eq(r.stdout, "a.lua\nluna fmt: 1 of 1 file(s) would change\n")
  luna(dir, { "fmt", "." })
  test.eq(fs.read(dir .. "/a.lua"), 'local fs = require("@std.fs")\nlocal json = require("@std.json")\nprint(json, fs)\n')
  fs.remove(dir, { recursive = true })
  dir = tree({ ["Luna.toml"] = PROJECT .. "\n[fmt]\nsort_requires = false\n", ["a.lua"] = source })
  test.eq(luna(dir, { "fmt", "--check" }).code, 0)
  fs.remove(dir, { recursive = true })
end)

test(".editorconfig: written from [fmt] in a project, kept current; one of the project's is warned about", function()
  local dir = tree({ ["Luna.toml"] = PROJECT .. "\n[fmt]\nindent_size = 4\n", ["a.lua"] = "print(1)\n" })
  luna(dir, { "fmt", "--check" })
  test.eq(fs.read(dir .. "/.editorconfig"), nil, "--check writes nothing")
  luna(dir, { "fmt" })
  local text = assert(fs.read(dir .. "/.editorconfig"))
  test.ok(text:find("^# Generated by luna") and text:find("\nindent_size = 4\n", 1, true), text)
  assert(fs.write(dir .. "/Luna.toml", PROJECT))
  luna(dir, { "fmt" })
  test.ok(assert(fs.read(dir .. "/.editorconfig")):find("\nindent_size = 2\n", 1, true))
  local own = "root = true\n\n[*.lua]\nindent_size = 4\nquote_style = double\n"
  assert(fs.write(dir .. "/.editorconfig", own))
  local r = luna(dir, { "fmt" })
  test.ok(r.stderr:find("warning[W0901]", 1, true) and r.stderr:find("indent_size", 1, true)
    and not r.stderr:find("quote_style", 1, true), r.stderr)
  test.eq(fs.read(dir .. "/.editorconfig"), own)
  fs.remove(dir, { recursive = true })
end)

test("luna lint's codestyle-check (L6007, off by default) reports what luna fmt would change, [fmt] included", function()
  local dir = tree({
    ["Luna.toml"] = PROJECT .. "\n[fmt]\nindent_size = 4\n",
    ["a.lua"] = "if x then\n  print(1)\nend\n",
    ["b.lua"] = "if x then\n    print(1)\nend\n",
  })
  test.eq(luna(dir, { "lint", "--format", "short" }).stdout:find("L6007", 1, true), nil)
  local r = luna(dir, { "lint", "--format", "short", "-W", "codestyle-check" })
  test.ok(r.stdout:find("a.lua:2:1: warning[L6007]", 1, true), r.stdout)
  test.ok(not r.stdout:find("b.lua:%d+:%d+: warning%[L6007%]"), r.stdout)
  -- An .editorconfig of the project's own says 2 spaces: luna fmt does
  -- not read it, and neither does codestyle-check.
  assert(fs.write(dir .. "/.editorconfig", "[*.lua]\nindent_size = 2\n"))
  r = luna(dir, { "lint", "--format", "short", "-W", "codestyle-check" })
  test.ok(r.stdout:find("a.lua:2:1: warning[L6007]", 1, true), r.stdout)
  test.ok(not r.stdout:find("b.lua:%d+:%d+: warning%[L6007%]"), r.stdout)
  fs.remove(dir, { recursive = true })
end)

test("codestyle-check reports what sorting requires would change, at its line", function()
  local dir = tree({
    ["Luna.toml"] = PROJECT,
    ["a.lua"] = '-- a\nlocal b = require("b")\nlocal a = require("a")\nprint(a, b)\n',
  })
  local r = luna(dir, { "lint", "--format", "short", "-W", "codestyle-check" })
  test.ok(r.stdout:find("a.lua:2:1: warning[L6007]", 1, true), r.stdout)
  fs.remove(dir, { recursive = true })
end)

posix("a file luna fmt must not rewrite: read-only refused (E0001), hard links kept, a FIFO refused", "modes and FIFOs",
  function()
    local dir = tree({ ["ro.lua"] = UGLY, ["a.lua"] = UGLY })
    assert(fs.chmod(dir .. "/ro.lua", "444"))
    assert(fs.link(dir .. "/a.lua", dir .. "/b.lua"))
    local r = luna(dir, { "fmt", "ro.lua", "a.lua" })
    test.eq(r.code, 1)
    test.ok(r.stderr:find("error[E0001]: ro.lua: the file is read-only", 1, true), r.stderr)
    test.eq({ fs.read(dir .. "/ro.lua"), fs.read(dir .. "/a.lua"), fs.read(dir .. "/b.lua") }, { UGLY, PRETTY, PRETTY })
    test.eq(assert(fs.stat(dir .. "/a.lua")).links, 2)
    assert(luna(dir, { "cc", "-x", "c", "-", "-o", "mkfifo" }, {
      stdin = "#include <sys/stat.h>\nint main(int c, char **v) { return mkfifo(v[1], 0600); }\n",
    }).code == 0)
    assert(process.run({ dir .. "/mkfifo", dir .. "/ff" }, { clear_env = true }))
    r = luna(dir, { "fmt", "ff" })
    test.eq(r.code, 1)
    test.ok(r.stderr:find("ff is not a file or a directory", 1, true), r.stderr)
    fs.remove(dir, { recursive = true })
  end)

test("a long string with spaces at a line's end, or an option that would change the code: left as it is (E0902)",
  function()
    local long = "local s = [[two:  \n]]\nprint(s)\n"
    local dir = tree({
      ["Luna.toml"] = PROJECT .. "\n[fmt]\nspace_around_math_operator = false\n",
      ["long.lua"] = long,
      ["minus.lua"] = "local d = a - -b\n",
    })
    local r = luna(dir, { "fmt" })
    test.eq(r.code, 1)
    test.ok(r.stderr:find("error[E0902]: long.lua", 1, true) and r.stderr:find("error[E0902]: minus.lua", 1, true),
      r.stderr)
    test.eq({ fs.read(dir .. "/long.lua"), fs.read(dir .. "/minus.lua") }, { long, "local d = a - -b\n" })
    fs.remove(dir, { recursive = true })
  end)

test("--check -: only - on stdout, exit 1, when stdin would change", function()
  local r = luna(".", { "fmt", "--check", "-" }, { stdin = UGLY })
  test.eq({ r.code, r.stdout }, { 1, "-\n" })
  r = luna(".", { "fmt", "--check", "-" }, { stdin = PRETTY })
  test.eq({ r.code, r.stdout }, { 0, "" })
end)

test("W0901 reads an .editorconfig's sections as editors do: [*], [*.{lua,md}], the last value", function()
  local dir = tree({ ["Luna.toml"] = PROJECT, ["a.lua"] = "print(1)\n" })
  assert(fs.write(dir .. "/.editorconfig", "[*.{md,lua}]\nindent_size = 4\n[*.md]\nquote_style = single\n"
    .. "[*]\nindent_size = 2\nmax_line_length = 80\n"))
  local r = luna(dir, { "fmt" })
  test.ok(r.stderr:find("warning[W0901]", 1, true) and r.stderr:find("max_line_length", 1, true), r.stderr)
  test.ok(not r.stderr:find("indent_size", 1, true) and not r.stderr:find("quote_style", 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

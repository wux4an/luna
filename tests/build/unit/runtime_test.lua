-- luna.cmd.build.runtime: VM + entry compiled per (target, mode) and cached.
-- Needs LUNA_CACHE_DIR (tests/build/run.sh sets it).
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local test = require("@std.test")
local runtime = require("luna.cmd.build.runtime")

local HOST = { triple = "x86_64-unknown-linux-musl", arch = "x86_64" }

local function env(values)
  return function(name) return values[name] end
end

local function read(file)
  local handle = assert(io.open(file, "rb"))
  local data = handle:read("*a")
  handle:close()
  return data
end

test("cache: LUNA_CACHE_DIR first", function()
  local dir = runtime.cache_dir(env({ LUNA_CACHE_DIR = "/c", XDG_CACHE_HOME = "/x", HOME = "/h" }))
  assert(dir == "/c", dir)
end)

test("cache: then XDG_CACHE_HOME/luna and HOME/.cache/luna", function()
  assert(runtime.cache_dir(env({ XDG_CACHE_HOME = "/x", HOME = "/h" })) == "/x/luna")
  assert(runtime.cache_dir(env({ HOME = "/h" })) == "/h/.cache/luna")
end)

test("cache: a relative directory is made absolute (LuaLS, started elsewhere, reads it too)", function()
  local fs = require("@std.fs")
  local dir = runtime.cache_dir(env({ LUNA_CACHE_DIR = "rel/cache" }))
  assert(dir == fs.absolute("rel/cache"), dir)
  assert(runtime.cache_dir(env({ XDG_CACHE_HOME = "x" })) == fs.absolute("x") .. "/luna")
end)

test("cache: without any variable it is an error that mentions LUNA_CACHE_DIR", function()
  local dir, err = runtime.cache_dir(env({}))
  assert(dir == nil and err:find("LUNA_CACHE_DIR"), err)
end)

test("compiles a relocatable object for the host and reuses it", function()
  local object, cached = assert(runtime.object(HOST, "speed"))
  local data = read(object)
  assert(data:sub(1, 4) == "\127ELF", "not an ELF")
  assert(data:byte(17) == 1, "e_type is not ET_REL") -- relocatable, little-endian
  assert(cached == false, "the first time it should not come from the cache")
  local again, cached_again = assert(runtime.object(HOST, "speed"))
  assert(again == object and cached_again == true)
end)

test("another mode is another cache entry", function()
  local speed = assert(runtime.object(HOST, "speed"))
  local size = assert(runtime.object(HOST, "size"))
  assert(speed ~= size)
end)

test("native @std module: its own relocatable object, cached", function()
  local object, cached = assert(runtime.std_object("json", HOST, "speed"))
  local data = read(object)
  assert(data:sub(1, 4) == "\127ELF" and data:byte(17) == 1, "not a relocatable ELF")
  assert(data:find("luaopen_std_json", 1, true), "luaopen_std_json is missing")
  assert(cached == false)
  local again, cached_again = assert(runtime.std_object("json", HOST, "speed"))
  assert(again == object and cached_again == true)
  assert(object ~= assert(runtime.object(HOST, "speed")))
end)

test("native @std module: each deps/<lib>/ is an include path, in order", function()
  local files = { "native.c", "deps/zlib/z.c", "deps/zlib/z.h", "deps/abc/psa/crypto.h", "deps/abc/a.c", "notes.txt" }
  test.eq(runtime.std_includes("/m", files), { "/m/deps/abc", "/m/deps/zlib" })
  test.eq(runtime.std_includes("/m", { "native.c" }), {})
  -- Libraries that keep sources in subdirectories (lexbor/core/…): the
  -- include path is still deps/<lib>/.
  test.eq(runtime.std_includes("/m", { "deps/lexbor/lexbor/core/base.c", "deps/lexbor/lexbor/html/parser.c" }),
    { "/m/deps/lexbor" })
end)

test("native @std module: every .c under the module is a source, nested ones too", function()
  test.eq(runtime.std_sources({ "native.c", "notes.md", "deps/a/a.c", "deps/a/a.h", "deps/lexbor/lexbor/core/base.c" }),
    { "native.c", "deps/a/a.c", "deps/lexbor/lexbor/core/base.c" })
end)

test("native @std module: a file named <part>_<system>.c is compiled for that system only", function()
  local files = { "native.c", "poll_linux.c", "poll_darwin.c", "poll_windows.c", "spawn_posix.c", "util.c",
    "deps/z/z_windows.c" }
  test.eq(runtime.std_sources(files, "linux"),
    { "native.c", "poll_linux.c", "spawn_posix.c", "util.c", "deps/z/z_windows.c" })
  test.eq(runtime.std_sources(files, "macos"),
    { "native.c", "poll_darwin.c", "spawn_posix.c", "util.c", "deps/z/z_windows.c" })
  test.eq(runtime.std_sources(files, "windows"), { "native.c", "poll_windows.c", "util.c", "deps/z/z_windows.c" })
  -- without a system every file is a source (the runtime's own directory)
  test.eq(#runtime.std_sources(files), 7)
end)

test("native @std module: only the exact suffixes are systems, in any directory, never in deps/", function()
  for _, name in ipairs({ "x_linux.c", "sub/x_posix.c", "deps/a/x_windows.c" }) do
    test.eq(runtime.std_for_system(name, "windows"), name:find("^deps/") ~= nil)
  end
  for _, name in ipairs({ "windows.c", "linux.c", "x_linuxy.c", "x_win32.c", "x_windows.h", "a_b.c", "_linux.c" }) do
    test.ok(runtime.std_for_system(name, "macos"), name)
  end
  test.ok(runtime.std_for_system("sub/x_posix.c", "macos"))
  test.ok(not runtime.std_for_system("sub/x_darwin.c", "linux"))
end)

test("native @std module: build.conf's sources follow the system rule too", function()
  local files = { "native.c", "a_linux.c", "a_windows.c" }
  local conf = { defines = {}, includes = {}, sources = { "native.c", "a_linux.c", "a_windows.c" } }
  test.eq(assert(runtime.std_build("/m", files, conf, "windows")).sources, { "native.c", "a_windows.c" })
  test.eq(assert(runtime.std_build("/m", files, conf, "linux")).sources, { "native.c", "a_linux.c" })
end)

test("native @std module: a module with per-system files builds for linux, macos and windows", function()
  -- tests/build/fixtures/stdperos: each per-system file refuses (#error) to be compiled for another system, and
  -- the portable layer needs the parts to link, so a wrong selection fails to compile or to link.
  local targets = require("luna.cmd.build.targets")
  local fs = require("@std.fs")
  local root = "tests/build/fixtures/stdperos"
  local files = assert(fs.list(root))
  local inputs = {}
  for _, file in ipairs(files) do inputs[#inputs + 1] = { name = "stdperos/" .. file, path = root .. "/" .. file } end
  local want = {
    linux = { "native.c", "part_linux.c", "part_posix.c" },
    macos = { "native.c", "part_darwin.c", "part_posix.c" },
    windows = { "native.c", "part_windows.c" },
  }
  for spec, os_name in pairs({ ["linux/amd64"] = "linux", ["macos/arm64"] = "macos", ["windows/amd64"] = "windows" }) do
    local target = assert(targets.resolve(spec, HOST.triple))
    test.eq(target.os, os_name)
    local sources = runtime.std_sources(files, target.os)
    test.eq(sources, want[os_name])
    local object, err = runtime.compile_object(target, "speed", {}, {
      name = "std-stdperos",
      label = "@std.stdperos",
      root = root,
      sources = sources,
      inputs = inputs,
      includes = { root },
    })
    assert(object, tostring(err) .. " (" .. spec .. ")")
  end
  -- the files of the other systems do not compile: the guards fire
  local target = assert(targets.resolve("windows/amd64", HOST.triple))
  local object = runtime.compile_object(target, "speed", {}, {
    name = "std-stdperos-all",
    label = "@std.stdperos",
    root = root,
    sources = runtime.std_sources(files),
    inputs = inputs,
    includes = { root },
  })
  test.eq(object, nil)
end)

test("native @std module: deps/<lib>/included/ is on the include path, never compiled", function()
  -- Sources another source #includes by name (expat's xcsinc.c).
  local files = { "native.c", "deps/expat/xmlparse.c", "deps/expat/included/xcsinc.c", "deps/expat/expat.h" }
  test.eq(runtime.std_sources(files), { "native.c", "deps/expat/xmlparse.c" })
  test.eq(runtime.std_includes("/m", files), { "/m/deps/expat", "/m/deps/expat/included" })
end)

test("build.conf: defines, includes and sources, comments and blank lines ignored", function()
  local conf = assert(runtime.std_build_conf(table.concat({
    "# PCRE2", "", "define HAVE_CONFIG_H", "  define PCRE2_CODE_UNIT_WIDTH=8  ", "include deps/pcre2/src",
    "source native.c", "source deps/pcre2/src/pcre2_compile.c",
  }, "\n")))
  test.eq(conf, {
    defines = { "HAVE_CONFIG_H", "PCRE2_CODE_UNIT_WIDTH=8" },
    includes = { "deps/pcre2/src" },
    sources = { "native.c", "deps/pcre2/src/pcre2_compile.c" },
  })
  test.eq(runtime.std_build_conf(""), { defines = {}, includes = {}, sources = {} })
end)

test("build.conf: errors name the line", function()
  local cases = {
    { "link m", "build.conf:1: unknown directive 'link'" },
    { "define\n", "build.conf:1: define needs a value" },
    { "# ok\ndefine 1X", "build.conf:2: invalid define '1X'" },
    { "include ../x", "build.conf:1: path leaves the module: ../x" },
    { "source /etc/x.c", "build.conf:1: path leaves the module: /etc/x.c" },
    { "source a/../../b.c", "build.conf:1: path leaves the module: a/../../b.c" },
    { "source a b", "build.conf:1: source takes one path" },
  }
  for _, case in ipairs(cases) do
    local conf, err = runtime.std_build_conf(case[1])
    test.eq({ conf, err }, { nil, case[2] })
  end
end)

test("build.conf: sources replace the default set, includes come after the default ones", function()
  local files = { "native.c", "build.conf", "deps/pcre2/src/a.c", "deps/pcre2/src/b.c", "deps/pcre2/src/pcre2.h" }
  local build = assert(runtime.std_build("/m", files, {
    defines = { "X=1" },
    includes = { "deps/pcre2/src" },
    sources = { "native.c", "deps/pcre2/src/b.c" },
  }))
  test.eq(build, {
    sources = { "native.c", "deps/pcre2/src/b.c" },
    includes = { "/m/deps/pcre2", "/m/deps/pcre2/src" },
    defines = { "X=1" },
  })
  -- Without a manifest: the defaults.
  test.eq(runtime.std_build("/m", files), {
    sources = { "native.c", "deps/pcre2/src/a.c", "deps/pcre2/src/b.c" },
    includes = { "/m/deps/pcre2" },
    defines = {},
  })
end)

test("build.conf: a source or include that does not exist is an error", function()
  local files = { "native.c", "deps/x/x.c" }
  local build, err = runtime.std_build("/m", files,
    { defines = {}, includes = {}, sources = { "native.c", "deps/x/y.c" } })
  test.eq({ build, err }, { nil, "build.conf: no such source: deps/x/y.c" })
  build, err = runtime.std_build("/m", files, { defines = {}, includes = { "deps/z" }, sources = {} })
  test.eq({ build, err }, { nil, "build.conf: no such directory: deps/z" })
end)

test("missing native module is a clear error", function()
  local object, err = runtime.std_object("nope", HOST, "speed")
  assert(object == nil and err:find("@std.nope", 1, true), err)
end)

test("target without an installed bundle is a clear error", function()
  local object, err = runtime.object({ triple = "sparc64-unknown-linux-musl", arch = "sparc64" }, "speed")
  assert(object == nil and err:find("sparc64%-unknown%-linux%-musl") and err:find("not installed"), err)
end)

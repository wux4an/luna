-- luna.build.runtime: VM + entry compiled per (target, mode) and cached.
-- Needs LUNA_CACHE_DIR (tests/build/run.sh sets it).
local runtime = require("luna.build.runtime")
local test = require("@std.test")

local HOST = {triple = "x86_64-unknown-linux-musl", arch = "x86_64"}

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
    local dir = runtime.cache_dir(env({LUNA_CACHE_DIR = "/c", XDG_CACHE_HOME = "/x", HOME = "/h"}))
    assert(dir == "/c", dir)
end)

test("cache: then XDG_CACHE_HOME/luna and HOME/.cache/luna", function()
    assert(runtime.cache_dir(env({XDG_CACHE_HOME = "/x", HOME = "/h"})) == "/x/luna")
    assert(runtime.cache_dir(env({HOME = "/h"})) == "/h/.cache/luna")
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
    local files = {"native.c", "deps/zlib/z.c", "deps/zlib/z.h", "deps/abc/psa/crypto.h", "deps/abc/a.c", "notes.txt"}
    test.eq(runtime.std_includes("/m", files), {"/m/deps/abc", "/m/deps/zlib"})
    test.eq(runtime.std_includes("/m", {"native.c"}), {})
    -- Libraries that keep sources in subdirectories (lexbor/core/…): the
    -- include path is still deps/<lib>/.
    test.eq(runtime.std_includes("/m", {"deps/lexbor/lexbor/core/base.c", "deps/lexbor/lexbor/html/parser.c"}),
        {"/m/deps/lexbor"})
end)

test("native @std module: every .c under the module is a source, nested ones too", function()
    test.eq(runtime.std_sources({"native.c", "notes.md", "deps/a/a.c", "deps/a/a.h", "deps/lexbor/lexbor/core/base.c"}),
        {"native.c", "deps/a/a.c", "deps/lexbor/lexbor/core/base.c"})
end)

test("native @std module: deps/<lib>/included/ is on the include path, never compiled", function()
    -- Sources another source #includes by name (expat's xcsinc.c).
    local files = {"native.c", "deps/expat/xmlparse.c", "deps/expat/included/xcsinc.c", "deps/expat/expat.h"}
    test.eq(runtime.std_sources(files), {"native.c", "deps/expat/xmlparse.c"})
    test.eq(runtime.std_includes("/m", files), {"/m/deps/expat", "/m/deps/expat/included"})
end)

test("missing native module is a clear error", function()
    local object, err = runtime.std_object("nope", HOST, "speed")
    assert(object == nil and err:find("@std.nope", 1, true), err)
end)

test("target without an installed bundle is a clear error", function()
    local object, err = runtime.object({triple = "sparc64-unknown-linux-musl", arch = "sparc64"}, "speed")
    assert(object == nil and err:find("sparc64%-unknown%-linux%-musl") and err:find("not installed"), err)
end)

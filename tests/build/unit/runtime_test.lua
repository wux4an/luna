-- luna.build.runtime: VM + entry compiled per (target, mode) and cached.
-- Needs LUNA_CACHE_DIR (tests/build/run.sh sets it).
local runtime = require("luna.build.runtime")

local HOST = {triple = "x86_64-unknown-linux-musl", arch = "x86_64"}

local failures = {}
local function case(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        failures[#failures + 1] = name .. ": " .. tostring(err)
    end
end

local function env(values)
    return function(name) return values[name] end
end

local function read(file)
    local handle = assert(io.open(file, "rb"))
    local data = handle:read("*a")
    handle:close()
    return data
end

case("cache: LUNA_CACHE_DIR first", function()
    local dir = runtime.cache_dir(env({LUNA_CACHE_DIR = "/c", XDG_CACHE_HOME = "/x", HOME = "/h"}))
    assert(dir == "/c", dir)
end)

case("cache: then XDG_CACHE_HOME/luna and HOME/.cache/luna", function()
    assert(runtime.cache_dir(env({XDG_CACHE_HOME = "/x", HOME = "/h"})) == "/x/luna")
    assert(runtime.cache_dir(env({HOME = "/h"})) == "/h/.cache/luna")
end)

case("cache: without any variable it is an error that mentions LUNA_CACHE_DIR", function()
    local dir, err = runtime.cache_dir(env({}))
    assert(dir == nil and err:find("LUNA_CACHE_DIR"), err)
end)

case("compiles a relocatable object for the host and reuses it", function()
    local object, cached = assert(runtime.object(HOST, "speed"))
    local data = read(object)
    assert(data:sub(1, 4) == "\127ELF", "not an ELF")
    assert(data:byte(17) == 1, "e_type is not ET_REL") -- relocatable, little-endian
    assert(cached == false, "the first time it should not come from the cache")
    local again, cached_again = assert(runtime.object(HOST, "speed"))
    assert(again == object and cached_again == true)
end)

case("another mode is another cache entry", function()
    local speed = assert(runtime.object(HOST, "speed"))
    local size = assert(runtime.object(HOST, "size"))
    assert(speed ~= size)
end)

case("target without an installed bundle is a clear error", function()
    local object, err = runtime.object({triple = "sparc64-unknown-linux-musl", arch = "sparc64"}, "speed")
    assert(object == nil and err:find("sparc64%-unknown%-linux%-musl") and err:find("not installed"), err)
end)

if #failures > 0 then
    error(#failures .. " case(s) failed:\n  " .. table.concat(failures, "\n  "), 0)
end

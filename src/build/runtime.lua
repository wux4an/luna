-- Runtime of the binaries (Lua 5.1.5 VM + src/runtime/runtime.c), compiled
-- per (target, mode) with the embedded compiler and cached as a single
-- relocatable object.
local internal = require("luna.internal")

local runtime = {}

-- C flags per mode (docs/specs/luna-build.md, "Optimization modes").
runtime.CFLAGS = {
    speed = {"-O2", "-ffunction-sections", "-fdata-sections"},
    size = {"-Os", "-ffunction-sections", "-fdata-sections"},
    debug = {"-O0", "-g"},
}

-- Common flags: Lua's (like luna) and -w, because they are warnings in
-- third-party code the user cannot fix.
local COMMON = {"-DLUA_USE_POSIX", "-w"}

-- $LUNA_CACHE_DIR -> $XDG_CACHE_HOME/luna -> $HOME/.cache/luna.
-- getenv can be injected for the tests (Lua 5.1 cannot change the environment).
function runtime.cache_dir(getenv)
    getenv = getenv or os.getenv
    local luna = getenv("LUNA_CACHE_DIR")
    if luna and luna ~= "" then
        return luna
    end
    local xdg = getenv("XDG_CACHE_HOME")
    if xdg and xdg ~= "" then
        return xdg .. "/luna"
    end
    local home = getenv("HOME")
    if home and home ~= "" then
        return home .. "/.cache/luna"
    end
    return nil, "nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"
end

local function read(file)
    local handle = io.open(file, "rb")
    if not handle then
        return nil
    end
    local data = handle:read("*a")
    handle:close()
    return data
end

function runtime.source_dir()
    return internal.prefix() .. "/lib/luna/runtime"
end

-- Cache key: everything that changes the object produced. The identity of
-- the executable (size + mtime) stands for the embedded compiler: a new
-- luna never reuses another one's objects.
local function cache_key(target, mode, source_dir, files, bundle)
    local exe = assert(internal.stat(internal.self_exe()))
    local parts = {
        "luna-runtime-1", target.triple, mode,
        table.concat(runtime.CFLAGS[mode], " "), table.concat(COMMON, " "),
        exe.size .. ":" .. exe.mtime,
        read(bundle .. "/luna.cfg") or "", read(bundle .. "/.packages") or "",
    }
    for _, name in ipairs(files) do
        parts[#parts + 1] = name
        parts[#parts + 1] = assert(read(source_dir .. "/" .. name))
    end
    return internal.sha256(table.concat(parts, "\0"))
end

local function remove_tree(dir)
    for _, name in ipairs(internal.list(dir) or {}) do
        os.remove(dir .. "/" .. name)
    end
    os.remove(dir)
end

-- target: {triple, arch}; mode: speed|size|debug; options: {verbose, getenv}
-- -> path of runtime.o, cached (bool) | nil, error
function runtime.object(target, mode, options)
    options = options or {}
    local prefix = internal.prefix()
    local bundle = prefix .. "/lib/luna/targets/" .. target.triple
    if not internal.stat(bundle .. "/luna.cfg") then
        return nil, ("target not installed: %s (missing %s)"):format(target.triple, bundle)
    end
    local source_dir = runtime.source_dir()
    local files = internal.list(source_dir)
    if not files then
        return nil, "runtime sources missing in " .. source_dir
    end
    table.sort(files)
    local cache, cache_err = runtime.cache_dir(options.getenv)
    if not cache then
        return nil, cache_err
    end

    local key = cache_key(target, mode, source_dir, files, bundle)
    local final_dir = ("%s/runtime/%s"):format(cache, key:sub(1, 32))
    local final = final_dir .. "/runtime.o"
    if internal.stat(final) then
        return final, true
    end

    -- It is compiled in a directory of this process and the result is
    -- published with rename (atomic): parallel builds do not collide.
    local work = ("%s/tmp/%d-%s"):format(cache, internal.pid(), key:sub(1, 16))
    local ok, err = internal.mkdir_p(work)
    if not ok then
        return nil, err
    end
    local jobs, objects, sources = {}, {}, {}
    for _, name in ipairs(files) do
        if name:match("%.c$") then
            local object = work .. "/" .. (name:gsub("%.c$", ".o"))
            sources[#sources + 1] = name
            local job = {"cc", "--target=" .. target.triple, "-I" .. source_dir}
            for _, flag in ipairs(runtime.CFLAGS[mode]) do job[#job + 1] = flag end
            for _, flag in ipairs(COMMON) do job[#job + 1] = flag end
            job[#job + 1] = "-c"
            job[#job + 1] = source_dir .. "/" .. name
            job[#job + 1] = "-o"
            job[#job + 1] = object
            jobs[#jobs + 1] = job
            objects[#objects + 1] = object
        end
    end
    if options.verbose then
        for _, job in ipairs(jobs) do
            io.stderr:write("luna ", table.concat(job, " "), "\n")
        end
    end
    local compiled, failed = internal.run(jobs)
    if not compiled then
        remove_tree(work)
        return nil, "compiling the runtime failed: " .. sources[failed] .. " (see the error above)"
    end

    local link = {"ld.lld", "-r", "-o", work .. "/runtime.o"}
    for _, object in ipairs(objects) do link[#link + 1] = object end
    if options.verbose then
        io.stderr:write("luna ", table.concat(link, " "), "\n")
    end
    if not internal.run({link}, 1) then
        remove_tree(work)
        return nil, "linking the runtime failed (see the error above)"
    end

    ok, err = internal.mkdir_p(final_dir)
    if ok then
        ok, err = os.rename(work .. "/runtime.o", final)
    end
    remove_tree(work)
    if not ok then
        return nil, err
    end
    return final, false
end

return runtime

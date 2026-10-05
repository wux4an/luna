-- Runtime of the binaries (Lua 5.1.5 VM + src/runtime/runtime.c), compiled
-- per (target, mode) with the embedded compiler and cached as a single
-- relocatable object.
local fs = require("@std.fs")
local internal = require("luna.internal")
local jobs = require("luna.build.jobs")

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

function runtime.source_dir()
    return internal.prefix() .. "/lib/luna/runtime"
end

-- Regular files under dir, recursively: sorted relative paths | nil.
local function files_under(dir, base, out)
    local names = fs.list(dir)
    if not names then
        return nil
    end
    out = out or {}
    for _, name in ipairs(names) do
        local relative = base and (base .. "/" .. name) or name
        local info = fs.stat(dir .. "/" .. name)
        if info and info.type == "dir" then
            files_under(dir .. "/" .. name, relative, out)
        elseif info and info.type == "file" then
            out[#out + 1] = relative
        end
    end
    return out
end

-- Cache key: everything that changes the object produced. The identity of
-- the executable (size + mtime) stands for the embedded compiler: a new
-- luna never reuses another one's objects.
local function cache_key(target, mode, spec, bundle)
    local exe = assert(fs.stat(internal.self_exe()))
    local parts = {
        "luna-object-1", spec.name, target.triple, mode,
        table.concat(runtime.CFLAGS[mode], " "), table.concat(COMMON, " "),
        exe.size .. ":" .. exe.mtime,
        fs.read(bundle .. "/luna.cfg") or "", fs.read(bundle .. "/.packages") or "",
    }
    for _, input in ipairs(spec.inputs) do
        parts[#parts + 1] = input.name
        parts[#parts + 1] = assert(fs.read(input.path))
    end
    return internal.sha256(table.concat(parts, "\0"))
end

-- Compiles the .c files of spec and joins them (ld.lld -r) into a
-- relocatable object, cached in <cache>/<spec.name>/<key>/<spec.name>.o.
-- spec: {name, label ("the runtime"), root, sources (.c relative to root),
--        inputs ({name, path}: what goes into the key), includes (dirs)}
-- -> path of the object, cached (bool) | nil, error
local function cached_object(target, mode, options, spec)
    options = options or {}
    local bundle = internal.prefix() .. "/lib/luna/targets/" .. target.triple
    if not fs.exists(bundle .. "/luna.cfg") then
        return nil, ("target not installed: %s (missing %s)"):format(target.triple, bundle)
    end
    local cache, cache_err = runtime.cache_dir(options.getenv)
    if not cache then
        return nil, cache_err
    end

    local key = cache_key(target, mode, spec, bundle)
    local final_dir = ("%s/%s/%s"):format(cache, spec.name, key:sub(1, 32))
    local final = ("%s/%s.o"):format(final_dir, spec.name)
    if fs.exists(final) then
        return final, true
    end

    -- It is compiled in a directory of this process and the result is
    -- published with rename (atomic): parallel builds do not collide.
    local work = ("%s/tmp/%d-%s-%s"):format(cache, internal.pid(), spec.name, key:sub(1, 16))
    local ok, err = fs.mkdir(work, {parents = true})
    if not ok then
        return nil, err
    end
    local compile_jobs, objects = {}, {}
    for _, source in ipairs(spec.sources) do
        local object = work .. "/" .. (source:gsub("/", "_"):gsub("%.c$", ".o"))
        local job = {"cc", "--target=" .. target.triple}
        -- Reproducible debug information: no build directory and no
        -- install location in it (docs/specs/build-project.md).
        job[#job + 1] = "-fdebug-compilation-dir=."
        job[#job + 1] = "-ffile-prefix-map=" .. internal.prefix() .. "=luna"
        for _, dir in ipairs(spec.includes) do job[#job + 1] = "-I" .. dir end
        for _, flag in ipairs(runtime.CFLAGS[mode]) do job[#job + 1] = flag end
        for _, flag in ipairs(COMMON) do job[#job + 1] = flag end
        job[#job + 1] = "-c"
        job[#job + 1] = spec.root .. "/" .. source
        job[#job + 1] = "-o"
        job[#job + 1] = object
        compile_jobs[#compile_jobs + 1] = job
        objects[#objects + 1] = object
    end
    if options.verbose then
        for _, job in ipairs(compile_jobs) do
            io.stderr:write("luna ", table.concat(job, " "), "\n")
        end
    end
    local compiled, failed = jobs.run(compile_jobs)
    if not compiled then
        fs.remove(work, {recursive = true})
        return nil, ("compiling %s failed: %s (see the error above)"):format(spec.label, spec.sources[failed])
    end

    local joined = ("%s/%s.o"):format(work, spec.name)
    local link = {"ld.lld", "-r", "-o", joined}
    for _, object in ipairs(objects) do link[#link + 1] = object end
    if options.verbose then
        io.stderr:write("luna ", table.concat(link, " "), "\n")
    end
    if not jobs.run({link}, 1) then
        fs.remove(work, {recursive = true})
        return nil, ("linking %s failed (see the error above)"):format(spec.label)
    end

    ok, err = fs.mkdir(final_dir, {parents = true})
    if ok then
        ok, err = fs.rename(joined, final)
    end
    fs.remove(work, {recursive = true})
    if not ok then
        return nil, err
    end
    return final, false
end

-- The C sources among a module's files (relative paths, at any depth),
-- except those under deps/<lib>/included/: sources that another source
-- #includes by name (expat's xcsinc.c), which do not compile alone.
function runtime.std_sources(files)
    local sources = {}
    for _, file in ipairs(files) do
        if file:match("%.c$") and not file:match("^deps/[^/]+/included/") then
            sources[#sources + 1] = file
        end
    end
    return sources
end

local function inputs_of(dir, files, label)
    local inputs = {}
    for _, file in ipairs(files) do
        inputs[#inputs + 1] = {name = label .. file, path = dir .. "/" .. file}
    end
    return inputs
end

-- The runtime: Lua VM + src/runtime/runtime.c.
-- target: {triple, arch}; mode: speed|size|debug; options: {verbose, getenv}
-- -> path of runtime.o, cached (bool) | nil, error
function runtime.object(target, mode, options)
    local source_dir = runtime.source_dir()
    local files = files_under(source_dir)
    if not files then
        return nil, "runtime sources missing in " .. source_dir
    end
    return cached_object(target, mode, options, {
        name = "runtime", label = "the runtime", root = source_dir,
        sources = runtime.std_sources(files), inputs = inputs_of(source_dir, files, ""),
        includes = {source_dir},
    })
end

-- The include paths a native module's C files get besides luna's own:
-- each of its deps/<lib>/ directories (third-party code fetched from
-- scripts/deps.lock) and their included/ subdirectories, sorted. xmake compiles luna's copy the same way.
-- root: the module's directory; files: its files, relative to root.
function runtime.std_includes(root, files)
    local seen, includes = {}, {}
    for _, file in ipairs(files) do
        local lib = file:match("^deps/([^/]+)/")
        local dir = lib and (file:match("^deps/[^/]+/included/") and lib .. "/included" or lib)
        if dir and not seen[dir] then
            seen[dir] = true
            includes[#includes + 1] = root .. "/deps/" .. dir
        end
    end
    table.sort(includes)
    return includes
end

-- A native @std module (lib/luna/std/<name>/: native.c + deps/), with the
-- Lua headers of the runtime and std/std.h.
-- -> path of the object, cached (bool) | nil, error
function runtime.std_object(name, target, mode, options)
    local std_dir = internal.prefix() .. "/lib/luna/std"
    local root = std_dir .. "/" .. name
    local files = files_under(root)
    if not files or not fs.is_file(root .. "/native.c") then
        return nil, ("native module not installed: @std.%s (missing %s/native.c)"):format(name, root)
    end
    local source_dir = runtime.source_dir()
    local inputs = inputs_of(root, files, name .. "/")
    -- The headers shared by every module (std.h, errors.h).
    for _, header in ipairs(fs.list(std_dir) or {}) do -- sorted
        if header:match("%.h$") then
            inputs[#inputs + 1] = {name = header, path = std_dir .. "/" .. header}
        end
    end
    for _, header in ipairs(files_under(source_dir) or {}) do
        if header:match("%.h$") then
            inputs[#inputs + 1] = {name = "runtime/" .. header, path = source_dir .. "/" .. header}
        end
    end
    return cached_object(target, mode, options, {
        name = "std-" .. name, label = "@std." .. name, root = root,
        sources = runtime.std_sources(files), inputs = inputs,
        includes = {internal.prefix() .. "/lib/luna", source_dir, unpack(runtime.std_includes(root, files))},
    })
end

return runtime

-- Runtime of the binaries (Lua 5.1.5 VM + src/runtime/runtime.c), compiled
-- per (target, mode) with the embedded compiler and cached as a single
-- relocatable object.
local fs = require("@std.fs")
local jobs = require("luna.cmd.build.jobs")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local runtime = {}

-- C flags per mode (internals/specs/luna-build.md, "Optimization modes").
runtime.CFLAGS = {
  speed = { "-O2", "-ffunction-sections", "-fdata-sections" },
  size = { "-Os", "-ffunction-sections", "-fdata-sections" },
  debug = { "-O0", "-g" },
}

-- Link flags per mode: speed and size remove unused sections and the symbols;
-- debug keeps everything.
runtime.LDFLAGS = {
  speed = { "-Wl,--gc-sections", "-s" },
  size = { "-Wl,--gc-sections", "-s" },
  debug = {},
}

-- Link flags of a target: Linux's and Windows' linker (ELF and MinGW) take --gc-sections and -s, macOS's takes
-- -dead_strip (and keeps its symbols: -s is a different option there).
---@param target {os?: string}
---@param mode string speed|size|debug
---@return string[]
function runtime.ldflags(target, mode)
  if target.os == "macos" then
    -- (luna_mirror_valid is a weak reference to luna's own frontend, which a program does not have)
    local flags = { "-Wl,-U,_luna_mirror_valid" }
    if mode ~= "debug" then flags[#flags + 1] = "-Wl,-dead_strip" end
    return flags
  end
  if target.os == "windows" then
    -- (the system's libraries @std's natives call into: an import library adds nothing to a program that does not
    -- use it)
    -- (and no time of the link in the header: the same sources give the same bytes)
    local flags = { "-Wl,--no-insert-timestamp" }
    for _, flag in ipairs(runtime.LDFLAGS[mode]) do flags[#flags + 1] = flag end
    for _, lib in ipairs({ "ws2_32", "bcrypt", "iphlpapi", "mswsock", "crypt32", "userenv" }) do
      flags[#flags + 1] = "-l" .. lib
    end
    return flags
  end
  return runtime.LDFLAGS[mode]
end

-- Common flags: Lua's (like luna) and -w, because they are warnings in
-- third-party code the user cannot fix. Windows has no POSIX layer.
local function common(target)
  if target.os == "windows" then
    return { "-w" }
  end
  return { "-DLUA_USE_POSIX", "-w" }
end

-- $LUNA_CACHE_DIR -> $XDG_CACHE_HOME/luna -> $HOME/.cache/luna.
-- getenv can be injected for the tests (Lua 5.1 cannot change the environment).
function runtime.cache_dir(getenv)
  getenv = getenv or os.getenv
  -- Absolute: LuaLS, which luna starts in other directories, reads it too.
  local luna = getenv("LUNA_CACHE_DIR")
  if luna and luna ~= "" then
    return fs.absolute(luna) or luna
  end
  local xdg = getenv("XDG_CACHE_HOME")
  if xdg and xdg ~= "" then
    return (fs.absolute(xdg) or xdg) .. "/luna"
  end
  local home = getenv("HOME")
  if home and home ~= "" and not (getenv("LOCALAPPDATA") and getenv("LOCALAPPDATA") ~= "") then
    return home .. "/.cache/luna"
  end
  -- Windows: %LOCALAPPDATA%\luna\cache
  local local_app = getenv("LOCALAPPDATA")
  if local_app and local_app ~= "" then
    return (local_app:gsub("\\", "/")) .. "/luna/cache"
  end
  if home and home ~= "" then
    return home .. "/.cache/luna"
  end
  return nil, t("nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"), "E0406"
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
    table.concat(runtime.CFLAGS[mode], " "), table.concat(common(target), " "),
    exe.size .. ":" .. exe.mtime,
    fs.read(bundle .. "/luna.cfg") or "", fs.read(bundle .. "/.packages") or "",
  }
  parts[#parts + 1] = spec.salt or ""
  for _, define in ipairs(spec.defines or {}) do parts[#parts + 1] = "-D" .. define end
  for _, include in ipairs(spec.salted_includes or {}) do parts[#parts + 1] = "-I" .. include end
  for _, input in ipairs(spec.inputs) do
    parts[#parts + 1] = input.name
    parts[#parts + 1] = assert(fs.read(input.path))
  end
  return internal.sha256(table.concat(parts, "\0"))
end

---Is the target's bundle (its toolchain: headers, libc, luna.cfg) installed? Checked for every target before
---any is compiled, so a missing one never leaves half of a dist written.
---@param target {triple: string}
---@return string? bundle its directory
---@return string? message
---@return string? code
function runtime.bundle(target)
  local bundle = internal.prefix() .. "/lib/luna/targets/" .. target.triple
  if not fs.exists(bundle .. "/luna.cfg") then
    return nil, t("target not installed: {triple} (missing {path})", { triple = target.triple, path = bundle }), "E0402"
  end
  return bundle
end

-- Compiles the .c files of spec and joins them (ld.lld -r) into a
-- relocatable object, cached in <cache>/<spec.name>/<key>/<spec.name>.o.
-- spec: {name, label ("the runtime"), root, sources (.c relative to root),
--        inputs ({name, path}: what goes into the key), includes (dirs),
--        defines (optional, NAME[=VALUE])}
-- -> path of the object, cached (bool) | nil, error
local function cached_object(target, mode, options, spec)
  options = options or {}
  local bundle, bundle_message, bundle_code = runtime.bundle(target)
  if not bundle then return nil, bundle_message, bundle_code end
  local cache, cache_err = runtime.cache_dir(options.getenv)
  if not cache then
    return nil, cache_err, "E0406"
  end

  local key = cache_key(target, mode, spec, bundle)
  local final_dir = ("%s/%s/%s"):format(cache, spec.name, key:sub(1, 32))
  -- (Linux's objects are joined into one relocatable object; COFF and Mach-O linkers cannot make one, so theirs
  -- are an archive, whose members the link takes as the program asks for them)
  local joined_as_archive = target.os == "windows" or target.os == "macos"
  local final = ("%s/%s.%s"):format(final_dir, spec.name, joined_as_archive and "a" or "o")
  if fs.exists(final) then
    return final, true
  end

  -- It is compiled in a directory of this process and the result is
  -- published with rename (atomic): parallel builds do not collide.
  local work = ("%s/tmp/%d-%s-%s"):format(cache, internal.pid(), spec.name, key:sub(1, 16))
  local ok, err = fs.mkdir(work, { parents = true })
  if not ok then
    return nil, err, "E0001"
  end
  local compile_jobs, objects = {}, {}
  for _, source in ipairs(spec.sources) do
    local object = work .. "/" .. (source:gsub("/", "_"):gsub("%.c$", ".o"))
    local job = { "cc", "--target=" .. target.triple }
    -- Reproducible debug information: no build directory and no
    -- install location in it (internals/specs/build-project.md).
    job[#job + 1] = "-fdebug-compilation-dir=."
    job[#job + 1] = "-ffile-prefix-map=" .. internal.prefix() .. "=luna"
    for _, dir in ipairs(spec.includes) do job[#job + 1] = "-I" .. dir end
    for _, define in ipairs(spec.defines or {}) do job[#job + 1] = "-D" .. define end
    for _, flag in ipairs(runtime.CFLAGS[mode]) do job[#job + 1] = flag end
    for _, flag in ipairs(common(target)) do job[#job + 1] = flag end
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
    fs.remove(work, { recursive = true })
    return nil,
      t("compiling {what} failed: {file} (see the error above)", { what = spec.label, file = spec.sources[failed] }),
      "E0404"
  end

  local joined = ("%s/%s.%s"):format(work, spec.name, joined_as_archive and "a" or "o")
  local link
  if joined_as_archive then
    link = { "ar", "rcs", joined }
  else
    link = { "ld.lld", "-r", "-o", joined }
  end
  for _, object in ipairs(objects) do link[#link + 1] = object end
  if options.verbose then
    io.stderr:write("luna ", table.concat(link, " "), "\n")
  end
  if not jobs.run({ link }, 1) then
    fs.remove(work, { recursive = true })
    return nil, t("linking {what} failed (see the error above)", { what = spec.label }), "E0405"
  end

  ok, err = fs.mkdir(final_dir, { parents = true })
  if ok then
    ok, err = fs.rename(joined, final)
  end
  fs.remove(work, { recursive = true })
  if not ok then
    return nil, err, "E0001"
  end
  return final, false
end

---Compiles C sources into one cached relocatable object (the runtime's and @std's way): `spec` is
---{name, label, root, sources, inputs, includes, defines, salt}; `salt` goes into the key.
---@return string? path
---@return boolean|string cached, or the message
---@return string? code
function runtime.compile_object(target, mode, options, spec)
  return cached_object(target, mode, options, spec)
end

-- The per-system rule of a native module's own files (internals/specs/native-per-os.md): a file named
-- `<part>_<system>.c` (system: linux, darwin, windows or posix = linux and darwin) is compiled only for targets of
-- that system; every other file of the module compiles everywhere. Files under deps/ are third-party code and
-- never follow it. scripts/xmake/std_build.lua and scripts/lib/std_conf.lua apply the same rule (a test checks
-- that the three agree). os_name is a target's `os` (linux, macos, windows); nil selects everything.
local SYSTEM_FILES = {
  linux = { linux = true, posix = true },
  macos = { darwin = true, posix = true },
  windows = { windows = true },
}

---Whether a module's file (relative path) is compiled for a target's system.
---@param file string
---@param os_name string? linux, macos or windows (nil: every file)
---@return boolean
function runtime.std_for_system(file, os_name)
  if not os_name or file:match("^deps/") then
    return true
  end
  local suffix = file:match("([^/]+)$"):match("^.+_(%l+)%.c$")
  if suffix ~= "linux" and suffix ~= "darwin" and suffix ~= "windows" and suffix ~= "posix" then
    return true
  end
  local allowed = SYSTEM_FILES[os_name]
  return allowed ~= nil and allowed[suffix] == true
end

-- The C sources among a module's files (relative paths, at any depth),
-- except those under deps/<lib>/included/: sources that another source
-- #includes by name (expat's xcsinc.c), which do not compile alone, and
-- (with os_name) the files of another system (runtime.std_for_system).
function runtime.std_sources(files, os_name)
  local sources = {}
  for _, file in ipairs(files) do
    if file:match("%.c$") and not file:match("^deps/[^/]+/included/") and runtime.std_for_system(file, os_name) then
      sources[#sources + 1] = file
    end
  end
  return sources
end

local function inputs_of(dir, files, label)
  local inputs = {}
  for _, file in ipairs(files) do
    inputs[#inputs + 1] = { name = label .. file, path = dir .. "/" .. file }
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
    return nil, t("runtime sources missing in {path}", { path = source_dir }), "E0410"
  end
  return cached_object(target, mode, options, {
    name = "runtime",
    label = t("the runtime"),
    root = source_dir,
    sources = runtime.std_sources(files),
    inputs = inputs_of(source_dir, files, ""),
    includes = { source_dir },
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

-- A path of build.conf: relative to the module and inside it.
local function inside(path)
  if path:sub(1, 1) == "/" then
    return false
  end
  local depth = 0
  for part in path:gmatch("[^/]+") do
    if part == ".." then
      depth = depth - 1
      if depth < 0 then
        return false
      end
    elseif part ~= "." then
      depth = depth + 1
    end
  end
  return true
end

-- Parses a module's build.conf (internals/specs/std-conventions.md, "Build
-- manifest"): `define NAME[=VALUE]`, `include DIR`, `source FILE`, `#`
-- comments. scripts/xmake/std_build.lua reads it the same way for xmake.
-- -> {defines, includes, sources} | nil, "build.conf:<line>: <message>"
function runtime.std_build_conf(text)
  local conf = { defines = {}, includes = {}, sources = {} }
  local number = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    number = number + 1
    local function fail(message)
      return nil, ("build.conf:%d: %s"):format(number, message), "E0411"
    end
    line = line:match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
      local directive, rest = line:match("^(%S+)%s*(.*)$")
      local list = ({ define = "defines", include = "includes", source = "sources" })[directive]
      if not list then
        return fail(t("unknown directive '{name}'", { name = directive }))
      elseif rest == "" then
        return fail(directive .. " needs a value")
      elseif rest:find("%s") then
        return fail(directive .. " takes one " .. (directive == "define" and "value" or "path"))
      elseif directive == "define" then
        if not rest:match("^[%a_][%w_]*$") and not rest:match("^[%a_][%w_]*=") then
          return fail(t("invalid define '{define}'", { define = rest }))
        end
      elseif not inside(rest) then
        return fail(t("path leaves the module: {path}", { path = rest }))
      end
      table.insert(conf[list], rest)
    end
  end
  return conf
end

-- What a native module compiles: its sources, include paths and defines,
-- from its files (relative to root) and its build.conf (conf, optional).
-- -> {sources, includes, defines} | nil, error
function runtime.std_build(root, files, conf, os_name)
  local build = { sources = runtime.std_sources(files, os_name), includes = runtime.std_includes(root, files), defines = {} }
  if not conf then
    return build
  end
  local present = {}
  for _, file in ipairs(files) do present[file] = true end
  if #conf.sources > 0 then
    for _, source in ipairs(conf.sources) do
      if not present[source] then
        return nil, "build.conf: " .. t("no such source: {path}", { path = source }), "E0411"
      end
    end
    build.sources = {}
    for _, source in ipairs(conf.sources) do
      if runtime.std_for_system(source, os_name) then
        build.sources[#build.sources + 1] = source
      end
    end
  end
  for _, dir in ipairs(conf.includes) do
    local prefix, found = dir:gsub("/+$", "") .. "/", false
    for _, file in ipairs(files) do
      if file:sub(1, #prefix) == prefix then
        found = true
        break
      end
    end
    if not found then
      return nil, "build.conf: " .. t("no such directory: {path}", { path = dir }), "E0411"
    end
    build.includes[#build.includes + 1] = root .. "/" .. dir
  end
  build.defines = conf.defines
  return build
end

-- A native @std module (lib/luna/std/<name>/: native.c + deps/), with the
-- Lua headers of the runtime and std/std.h.
-- -> path of the object, cached (bool) | nil, error
function runtime.std_object(name, target, mode, options)
  local std_dir = internal.prefix() .. "/lib/luna/std"
  local root = std_dir .. "/" .. name
  local files = files_under(root)
  if not files or not fs.is_file(root .. "/native.c") then
    return nil,
      t("native module not installed: @std.{name} (missing {path})", { name = name, path = root .. "/native.c" }),
      "E0409"
  end
  local source_dir = runtime.source_dir()
  local inputs = inputs_of(root, files, name .. "/")
  -- The headers shared by every module (std.h, errors.h).
  for _, header in ipairs(fs.list(std_dir) or {}) do -- sorted
    if header:match("%.h$") then
      inputs[#inputs + 1] = { name = header, path = std_dir .. "/" .. header }
    end
  end
  for _, header in ipairs(files_under(source_dir) or {}) do
    if header:match("%.h$") then
      inputs[#inputs + 1] = { name = "runtime/" .. header, path = source_dir .. "/" .. header }
    end
  end
  -- Its build.conf, if any (it is one of the files: also in the key).
  local conf
  if fs.is_file(root .. "/build.conf") then
    local err
    conf, err = runtime.std_build_conf(assert(fs.read(root .. "/build.conf")))
    if not conf then
      return nil, ("@std.%s: %s"):format(name, err), "E0411"
    end
  end
  local build, err, code = runtime.std_build(root, files, conf, target.os)
  if not build then
    return nil, ("@std.%s: %s"):format(name, err), code or "E0411"
  end
  return cached_object(target, mode, options, {
    name = "std-" .. name,
    label = "@std." .. name,
    root = root,
    sources = build.sources,
    inputs = inputs,
    defines = build.defines,
    includes = { internal.prefix() .. "/lib/luna", source_dir, unpack(build.includes) },
  })
end

return runtime

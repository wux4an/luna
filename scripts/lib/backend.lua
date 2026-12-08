-- The backend without docker (internals/specs/release-pipeline.md, phase 2): what gen 0's container
-- makes, made from Alpine's packages and LLVM's sources by a luna given to it.
--
--   * the target's `llvm22-static`/`clang22-static` libraries and headers, libstdc++ and zlib/zstd come
--     from the pinned `.apk` files (scripts/backend.lock, every download checked by sha256);
--   * LLD, Clang's cc1/cc1as and the LLVM tools come from the pinned LLVM sources, compiled by
--     `luna c++ -target <triple>` (scripts/lib/backend_units.lua keeps the file lists);
--   * the options of those tools (`.td`) are turned into code by a small llvm-tblgen luna builds for the
--     machine it runs on, from the same sources and libraries;
--   * everything is joined with `luna ld.lld -r` into lib/luna/host/<triple>/libluna_backend.a, with the
--     libstdc++, zlib and zstd archives luna links beside it.
--
-- The compiler is any luna: an earlier build, the seed, or the one that runs the task. The same code serves
-- every architecture, which is how luna gets the backend of the lunas it cross-compiles (phase 3).
local archive = require("@std.archive")
local async = require("@std.async")
local crypto = require("@std.crypto")
local env = require("@std.env")
local fs = require("@std.fs")
local client = require("@std.http.client")
local process = require("@std.process")
local units = require("scripts.lib.backend_units")
local deps = require("scripts.lib.deps")
local stamp = require("scripts.lib.stamp")

local backend = {}

---The architectures luna builds a backend for, with their triples and the names `luna build -t` gives them.
backend.ARCHS = {
  x86_64 = { triple = "x86_64-unknown-linux-musl", target = "linux/amd64" },
  aarch64 = { triple = "aarch64-unknown-linux-musl", target = "linux/arm64" },
  riscv64 = { triple = "riscv64-unknown-linux-musl", target = "linux/rv64" },
  -- macOS: no Alpine packages, so LLVM and Clang are compiled from the pinned sources (backend_src.lua)
  ["aarch64-macos"] = {
    triple = "aarch64-apple-darwin",
    target = "macos/arm64",
    os = "macos",
    from_sources = true,
    native = "AArch64",
  },
  ["x86_64-macos"] = {
    triple = "x86_64-apple-darwin",
    target = "macos/amd64",
    os = "macos",
    from_sources = true,
    native = "X86",
  },
  -- Windows (MinGW): the same
  ["x86_64-windows"] = {
    triple = "x86_64-unknown-windows-gnu",
    target = "windows/amd64",
    os = "windows",
    from_sources = true,
    native = "X86",
  },
}

---The key of `backend.ARCHS` that a name stands for: the key itself or a `luna build -t` target (`macos/arm64`).
---@param name string
---@return string? key
---@return table? info
function backend.resolve(name)
  if backend.ARCHS[name] then return name, backend.ARCHS[name] end
  for key, info in pairs(backend.ARCHS) do
    if info.target == name then return key, info end
  end
end

---The architecture of the machine that runs this (`env.arch` names it as `luna build -t` does).
---@return string arch `x86_64`, `aarch64` or `riscv64`
function backend.host_arch()
  for arch, info in pairs(backend.ARCHS) do
    if info.target == "linux/" .. env.arch then return arch end
  end
  error("the backend has no build for the architecture " .. env.arch)
end

local function fields(line)
  local list = {}
  for field in line:gsub("#.*", ""):gmatch("%S+") do list[#list + 1] = field end
  return list
end

---scripts/backend.lock and scripts/alpine.lock -> `{branch, tag, version, source = {url, sha256},
---apk = {[arch] = {[name] = {version, sha256}}}}`.
---@return table
function backend.lock()
  local result = { apk = {} }
  for line in assert(fs.lines("scripts/alpine.lock")) do
    local f = fields(line)
    if f[1] == "branch" then
      result.branch = f[2]
    elseif f[1] == "llvm-tag" then
      result.tag = f[2]
      result.version = f[2]:gsub("^llvmorg%-", "")
    end
  end
  for line in assert(fs.lines("scripts/backend.lock")) do
    local f = fields(line)
    if f[1] == "llvm-src" then
      result.source = { url = f[2], sha256 = f[3] }
    elseif f[1] == "apk" then
      -- apk <arch> <package> <version> <sha256>
      result.apk[f[2]] = result.apk[f[2]] or {}
      result.apk[f[2]][f[3]] = { version = f[4], sha256 = f[5] }
    end
  end
  assert(result.branch and result.tag and result.source, "scripts/alpine.lock or scripts/backend.lock is incomplete")
  return result
end

local function log(...) print("backend: " .. string.format(...)) end

local function sha256_of(path) return stamp.sha256_file(path) end

---Fetches `url` into `file.part` as a stream (the packages and the sources are larger than the client's limit for
---a body in memory), checking the sha256 as it goes; true, or nil and a message.
local function fetch_to(url, sha256, file)
  -- (HTTP/1.1: over HTTP/2 the client's connection window of 64 KiB held a download to 400 KB/s)
  local response, err = client.new({ http2 = false, max_response_bytes = 2 * 1024 * 1024 * 1024 }):fetch(url, {
    stream = true,
    timeout = 900,
  })
  if not response then return nil, err end
  if not response.ok then return nil, ("%s: HTTP %d"):format(url, response.status) end
  local out, open_err = fs.open(file .. ".part", "w")
  if not out then return nil, open_err end
  local hasher = crypto.hasher("sha256")
  while true do
    local chunk, read_err = response:read(1024 * 1024)
    if chunk == nil then
      if read_err then
        out:close()
        return nil, read_err
      end
      break
    end
    hasher:update(chunk)
    out:write(chunk)
  end
  out:close()
  local got = hasher:digest()
  if got ~= sha256 then return nil, ("sha256 %s, but the lock says %s"):format(got, sha256) end
  return true
end

---Downloads `url` to `file` unless the file is there with that sha256; dies on a mismatch.
local function download(url, sha256, file, label)
  if fs.is_file(file) and sha256_of(file) == sha256 then return end
  log("downloading %s", label)
  assert(fs.mkdir(file:match("^(.*)/[^/]*$"), { parents = true }))
  local ok, message
  for attempt = 1, deps.fetch_attempts do
    ok, message = fetch_to(url, sha256, file)
    if ok then break end
    if attempt < deps.fetch_attempts then
      log("%s: %s (attempt %d of %d)", label, message, attempt + 1, deps.fetch_attempts)
      deps.fetch_wait(attempt)
    end
  end
  if not ok then
    fs.remove(file .. ".part")
    error(("%s: %s"):format(label, message), 0)
  end
  assert(fs.rename(file .. ".part", file))
end

backend.download = download

local function mirror(lock)
  return (env.get("LUNA_ALPINE_MIRROR") or "https://dl-cdn.alpinelinux.org/alpine") .. "/" .. lock.branch
end

---Extracts what a package holds of use (headers and archives) into `dest`, once per (name, hash).
local function extract_package(lock, arch, name)
  local entry = assert(lock.apk[arch] and lock.apk[arch][name],
    ("scripts/backend.lock has no %s for %s"):format(name, arch))
  local file = (".downloads/alpine/%s/%s-%s.apk"):format(arch, name, entry.version)
  local dest = ("build/backend/pkgs/%s/%s-%s"):format(arch, name, entry.version)
  if fs.read(dest .. "/.sha256") == entry.sha256 then return dest end
  download(("%s/main/%s/%s-%s.apk"):format(mirror(lock), arch, name, entry.version), entry.sha256, file,
    ("%s %s (%s)"):format(name, entry.version, arch))
  assert(fs.remove(dest, { recursive = true }))
  log("unpacking %s", name)
  assert(archive.extract(file, dest, {
    max = false,
    entries = false,
    filter = function(item) return item.name:find("^usr/") ~= nil end,
  }))
  assert(fs.write(dest .. "/.sha256", entry.sha256))
  return dest
end

---The pinned packages of one architecture, extracted: `{[name] = dir}`.
---@param lock table
---@param arch string
---@return table<string, string>
function backend.packages(lock, arch)
  local dirs = {}
  for _, name in ipairs(units.packages) do dirs[name] = extract_package(lock, arch, name) end
  return dirs
end

---The LLVM sources the backend compiles, extracted once: the directory of `lld/`, `llvm/`, `clang/`.
---With `full`, the libraries' sources and headers too (`units.full_keep`), for a target built from sources.
---@param lock table
---@param full? boolean
---@return string dir
function backend.sources(lock, full)
  local file = (".downloads/llvm-project-%s.tar.gz"):format(lock.version)
  local dest = "build/backend/src/llvm-project-" .. lock.version .. (full and "-full" or "")
  local prefixes = full and units.full_prefixes or units.source_prefixes
  local key = lock.source.sha256 .. "\n" .. table.concat(prefixes, "\n") .. (full and "\n" .. table.concat(
    (function()
      local names = {}
      for name in pairs(units.full_targets) do names[#names + 1] = name end
      table.sort(names)
      return names
    end)(), ",") or "")
  if fs.read(dest .. "/.key") == key then return dest end
  download(lock.source.url, lock.source.sha256, file, "LLVM " .. lock.version .. "'s sources")
  assert(fs.remove(dest, { recursive = true }))
  log("unpacking the sources of LLVM %s", lock.version)
  assert(archive.extract(file, dest, {
    strip = 1,
    max = false,
    entries = false,
    filter = function(item)
      if full then return units.full_keep(item.name) end
      for _, prefix in ipairs(prefixes) do
        if item.name:sub(1, #prefix) == prefix then return true end
      end
      return false
    end,
  }))
  assert(fs.write(dest .. "/.key", key))
  return dest
end

---Where libstdc++'s headers are in its package: the version directory and the one with `c++config.h`.
local function libstdcxx_includes(dir)
  local base = dir .. "/usr/include/c++"
  local versions = assert(fs.glob(base .. "/*"))
  table.sort(versions)
  assert(#versions > 0, "libstdc++'s headers are missing in " .. dir)
  local machine = assert(fs.glob(versions[1] .. "/*-alpine-linux-musl"))[1]
  return { versions[1], machine }
end

---The flags every C++ file of the backend is compiled with (and the key that says when they changed).
local function cxx_flags(triple, dirs)
  local root = assert(fs.absolute("."))
  local flags = { "-target", triple, "-std=c++17", "-O2", "-DNDEBUG", "-w", "-nostdinc++" }
  for _, include in ipairs(libstdcxx_includes(dirs["libstdc++-dev"])) do
    flags[#flags + 1] = "-isystem"
    flags[#flags + 1] = include
  end
  for _, include in ipairs({
    dirs["llvm22-dev"] .. "/usr/lib/llvm22/include",
    dirs["clang22-dev"] .. "/usr/lib/llvm22/include",
    dirs["zlib-dev"] .. "/usr/include",
    dirs["zstd-dev"] .. "/usr/include",
  }) do
    flags[#flags + 1] = "-isystem"
    flags[#flags + 1] = include
  end
  -- (nothing with the path of the build may reach an object)
  flags[#flags + 1] = "-ffile-prefix-map=" .. root .. "=."
  flags[#flags + 1] = "-fdebug-compilation-dir=."
  return flags
end

---Runs `jobs` of `n` at a time (each `fn()` returns true or nil and a message); stops at the first failure.
local function parallel(list, n, fn)
  local failure
  local sem = async.semaphore(n)
  async.group(function(g)
    for _, item in ipairs(list) do
      g:spawn(function()
        sem:with(function()
          if failure then return end
          local ok, message = fn(item)
          if not ok then failure = failure or message end
        end)
      end)
    end
  end)
  return failure == nil, failure
end

backend.parallel = parallel

---The pieces the module that builds from sources (backend_src.lua) shares.
backend.cxx_flags = cxx_flags
backend.log = log

---What a job's object was made from: the source's sha256 (and, for luna's own files, its headers').
local function source_key(job)
  local data = assert(fs.read(job[1]), "backend: " .. job[1] .. " does not exist")
  return crypto.sha256(data .. (job[4] or ""))
end

---Compiles C++ sources to objects, those whose object is missing or was made from another source (the
---sha256 of its source is kept beside it: a cache restored by CI has newer or older times than the
---checkout's): `jobs` is a list of `{source, object, flags?, salt?}`.
local function compile(luna, base, jobs, n)
  local todo = {}
  for _, job in ipairs(jobs) do
    job.key = source_key(job)
    if not fs.is_file(job[2]) or fs.read(job[2] .. ".key") ~= job.key then todo[#todo + 1] = job end
  end
  if #todo == 0 then return end
  log("compiling %d of %d C++ files", #todo, #jobs)
  local done = 0
  local ok, message = parallel(todo, n, function(job)
    assert(fs.mkdir(job[2]:match("^(.*)/[^/]*$"), { parents = true }))
    fs.remove(job[2] .. ".key")
    -- (a C file takes its own flags only: the C++ ones, -std=c++17 among them, are not for it)
    local c_file = job[1]:match("%.c$") ~= nil
    local cmd = { luna, c_file and "cc" or "c++" }
    if c_file then
      for _, flag in ipairs({ "-target", job.triple or base[2], "-O2", "-DNDEBUG", "-w" }) do cmd[#cmd + 1] = flag end
      for _, flag in ipairs(base) do
        if flag:match("^%-[IDi]") or flag:match("^%-ffile%-prefix") or flag:match("^%-fdebug") then cmd[#cmd + 1] = flag end
      end
    else
      for _, flag in ipairs(base) do cmd[#cmd + 1] = flag end
    end
    for _, flag in ipairs(job[3] or {}) do cmd[#cmd + 1] = flag end
    for _, word in ipairs({ "-c", job[1], "-o", job[2] .. ".part" }) do cmd[#cmd + 1] = word end
    local result, err = process.run(cmd, { stderr = "stdout" })
    if not result or not result.ok then
      fs.remove(job[2] .. ".part")
      return nil, ("%s: %s"):format(job[1], err or result.stdout)
    end
    assert(fs.rename(job[2] .. ".part", job[2]))
    assert(fs.write(job[2] .. ".key", job.key))
    done = done + 1
    if done % 20 == 0 then log("  %d of %d", done, #todo) end
    return true
  end)
  if not ok then error("backend: compilation failed: " .. tostring(message), 0) end
end

local function object_name(dir, source)
  return dir .. "/" .. source:gsub("/", "_"):gsub("%.%w+$", "") .. ".o"
end

---Builds llvm-tblgen's option parser generator for the machine the build runs on, in `work`.
local function build_tblgen(luna, lock, source, host_arch, n)
  local triple = backend.ARCHS[host_arch].triple
  local dirs = backend.packages(lock, host_arch)
  local work = "build/backend/tools/" .. host_arch
  local out = work .. "/tblgen"
  local inputs = lock.source.sha256 .. table.concat(units.tblgen, ",")
  if fs.is_file(out) and fs.read(work .. "/key") == inputs then return out end
  local base = cxx_flags(triple, dirs)
  for _, flag in ipairs({ "-O1", "-I" .. source .. "/llvm/utils/TableGen" }) do base[#base + 1] = flag end
  local jobs, objects = {}, {}
  for _, name in ipairs(units.tblgen) do
    local object = object_name(work .. "/obj", name)
    jobs[#jobs + 1] = { source .. "/llvm/utils/TableGen/" .. name .. ".cpp", object }
    objects[#objects + 1] = object
  end
  compile(luna, base, jobs, n)
  local lib = dirs["llvm22-static"] .. "/usr/lib/llvm22/lib"
  local cmd = { luna, "c++", "-target", triple }
  for _, object in ipairs(objects) do cmd[#cmd + 1] = object end
  for _, word in ipairs({ "-o", out, "-L" .. lib, "-L" .. dirs["libstdc++-dev"] .. "/usr/lib",
    "-L" .. dirs["zlib-static"] .. "/usr/lib", "-L" .. dirs["zstd-static"] .. "/usr/lib", "-Wl,--start-group" }) do
    cmd[#cmd + 1] = word
  end
  for _, name in ipairs(units.tblgen_libs) do cmd[#cmd + 1] = "-l" .. name end
  for _, word in ipairs({ "-Wl,--end-group", "-l:libstdc++.a", "-lz", "-lzstd", "-lunwind" }) do cmd[#cmd + 1] = word end
  local result, err = process.run(cmd, { stderr = "stdout" })
  if not result or not result.ok then error("backend: linking tblgen failed: " .. tostring(err or result.stdout), 0) end
  assert(fs.write(work .. "/key", inputs))
  return out
end

---Writes `text` to `path` unless it is there.
local function put(path, text)
  if fs.read(path) == text then return end
  assert(fs.mkdir(path:match("^(.*)/[^/]*$"), { parents = true }))
  assert(fs.write(path, text))
end

---Generates the option parsers of a tool: `<dir>/<name>.td` -> `<gen>/<name>.inc`.
local function tablegen(tblgen, include, dir, names, gen)
  assert(fs.mkdir(gen, { parents = true }))
  for _, name in ipairs(names) do
    local input, output = dir .. "/" .. name .. ".td", gen .. "/" .. name .. ".inc"
    local source, made = fs.stat(input), fs.stat(output)
    local program = fs.stat(tblgen)
    if not (made and made.mtime >= source.mtime and made.mtime >= program.mtime) then
      local result, err = process.run({ tblgen, "-gen-opt-parser-defs", "-I", include, "-I", dir, input, "-o",
        output .. ".part" }, { stderr = "stdout" })
      if not result or not result.ok then error("backend: tblgen " .. input .. ": " .. tostring(err or result.stdout), 0) end
      assert(fs.rename(output .. ".part", output))
    end
  end
end

---`luna c++` options for the backend's files, and their list of jobs.
---@param luna string
---@param arch string
---@param opts {jobs: integer}
---@return string[] objects
---@return string[] libs
---@return table dirs
local function compile_backend(luna, lock, info, source, ctx, tblgen, opts)
  local triple = info.triple
  local work = "build/backend/" .. triple
  local base = ctx.base
  local llvm_include = ctx.llvm_include

  -- What CMake would write: LLD's version, and no revision.
  local gen = work .. "/gen"
  put(gen .. "/include/lld/Common/Version.inc",
    ('#define LLD_VERSION_STRING "%s"\n#undef LLD_REVISION\n#undef LLD_REPOSITORY\n'):format(lock.version))
  put(gen .. "/include/VCSVersion.inc", "")
  tablegen(tblgen, llvm_include, source .. "/lld/ELF", { "Options" }, gen .. "/lld-elf")
  tablegen(tblgen, llvm_include, source .. "/lld/COFF", { "Options" }, gen .. "/lld-coff")
  tablegen(tblgen, llvm_include, source .. "/lld/MinGW", { "Options" }, gen .. "/lld-mingw")
  tablegen(tblgen, llvm_include, source .. "/lld/MachO", { "Options" }, gen .. "/lld-macho")

  local jobs, objects = {}, {}
  local function add(src, group, flags, salt)
    local object = object_name(work .. "/obj/" .. group, (src:gsub("^.*/([^/]+/[^/]+)$", "%1")))
    jobs[#jobs + 1] = { src, object, flags, salt }
    objects[#objects + 1] = object
  end

  local lld_flags = { "-I" .. source .. "/lld/include", "-I" .. gen .. "/include" }
  for _, name in ipairs(units.lld_common) do
    add(source .. "/lld/Common/" .. name .. ".cpp", "lld-common", lld_flags)
  end
  local elf_flags = { "-I" .. source .. "/lld/include", "-I" .. source .. "/lld/ELF", "-I" .. gen .. "/include", "-I" ..
  gen .. "/lld-elf" }
  for _, name in ipairs(units.lld_elf) do
    add(source .. "/lld/ELF/" .. name .. ".cpp", "lld-elf", elf_flags)
  end

  for _, driver in ipairs({ { "coff", "COFF", "lld_coff" }, { "mingw", "MinGW", "lld_mingw" },
    { "macho", "MachO", "lld_macho" } }) do
    local flags = { "-I" .. source .. "/lld/include", "-I" .. source .. "/lld/" .. driver[2], "-I" .. gen .. "/include",
      "-I" .. gen .. "/lld-" .. driver[1], "-I" .. source .. "/libunwind/include" }
    for _, name in ipairs(units[driver[3]]) do
      add(source .. "/lld/" .. driver[2] .. "/" .. name .. ".cpp", "lld-" .. driver[1], flags)
    end
  end

  -- luna's own glue
  local headers = {}
  for _, file in ipairs(fs.glob("src/backend/*.h")) do headers[#headers + 1] = assert(fs.read(file)) end
  local salt = table.concat(headers)
  local glue = fs.glob("src/backend/*.cpp")
  table.sort(glue)
  for _, file in ipairs(glue) do
    add(file, "glue", { "-Isrc/backend", "-I" .. source .. "/lld/include", "-I" .. gen .. "/include" }, salt)
  end

  -- Clang's and LLVM's tools, unchanged
  for _, tool in ipairs(units.tools) do
    local dir = source .. "/" .. tool.dir
    local flags = { "-I" .. dir }
    if tool.tablegen then
      local tool_gen = gen .. "/" .. tool.dir:match("[^/]+$")
      tablegen(tblgen, llvm_include, dir, tool.tablegen, tool_gen)
      flags[#flags + 1] = "-I" .. tool_gen
    end
    for _, name in ipairs(tool.files) do add(dir .. "/" .. name .. ".cpp", "tools", flags) end
  end

  -- (the key of the flags: a changed command line or lock compiles everything again)
  local key = table.concat(base, " ") .. "\n" .. lock.source.sha256
  if fs.read(work .. "/obj/key") ~= key then
    assert(fs.remove(work .. "/obj", { recursive = true }))
    put(work .. "/obj/key", key)
  end
  if opts.only then
    -- (to try a change on some files: `luna task backend -- x86_64 --only Arch/X86`)
    local picked = {}
    for _, job in ipairs(jobs) do
      if job[1]:find(opts.only, 1, true) then picked[#picked + 1] = job end
    end
    compile(luna, base, picked, opts.jobs)
    return nil
  end
  compile(luna, base, jobs, opts.jobs)
  table.sort(objects)
  return objects, work
end

---The static LLVM and Clang libraries of Alpine's packages, in the order they are joined.
local function package_libs(dirs)
  local libs = {}
  for _, pattern in ipairs({ dirs["clang22-static"] .. "/usr/lib/llvm22/lib/libclang*.a",
    dirs["llvm22-static"] .. "/usr/lib/llvm22/lib/libLLVM*.a" }) do
    -- Sorted: which members `ld -r` pulls depends on the order of the archives.
    local found = assert(fs.glob(pattern))
    table.sort(found)
    for _, lib in ipairs(found) do
      -- libclang.a is libclang's C API (CIndex); luna does not use it.
      if lib:match("[^/]*$") ~= "libclang.a" then libs[#libs + 1] = lib end
    end
  end
  assert(#libs > 2, "the static LLVM and Clang libraries were not found")
  return libs
end

backend.compile = compile
backend.compile_backend = compile_backend
backend.put = put
backend.object_name = object_name
backend.build_tblgen = build_tblgen

---Builds `lib/luna/host/<triple>/` (the backend and the C++ libraries luna links with it) for `arch`, and
---`lib/clang/22/include`, with the compiler `luna`.
---@param opts? {luna?: string, arch?: string, jobs?: integer, only?: string}
---@return string dir the host bundle's directory
function backend.build(opts)
  opts = opts or {}
  local luna = assert(fs.absolute(opts.luna or env.get("LUNA") or env.executable()))
  local arch = opts.arch or backend.host_arch()
  local info = assert(backend.ARCHS[arch], "unsupported architecture " .. arch)
  local jobs = opts.jobs or tonumber(env.get("LUNA_JOBS")) or 2
  local lock = backend.lock()
  local dest = "lib/luna/host/" .. info.triple
  local out = dest .. "/libluna_backend.a"

  if info.from_sources then
    -- A target Alpine has no packages for (macOS): LLVM and Clang compiled from the pinned sources.
    return require("scripts.lib.backend_src").build(backend, luna, lock, arch, info,
      { jobs = jobs, only = opts.only, libs = opts.libs })
  end

  local source = backend.sources(lock)
  local dirs = backend.packages(lock, arch)
  local tblgen = build_tblgen(luna, lock, source, backend.host_arch(), jobs)
  local objects, work = compile_backend(luna, lock, info, source,
    { base = cxx_flags(info.triple, dirs), llvm_include = dirs["llvm22-dev"] .. "/usr/lib/llvm22/include" }, tblgen,
    { jobs = jobs, only = opts.only })
  if not objects then return dest end
  local libs = package_libs(dirs)

  -- Clang's own headers (the compiler's, not the target's): the package keeps them for every architecture.
  local headers = "lib/clang/22/include"
  if not fs.is_dir(headers) then
    assert(fs.mkdir("lib/clang/22", { parents = true }))
    assert(fs.copy(dirs["clang22-headers"] .. "/usr/lib/llvm22/lib/clang/22/include", headers, { recursive = true }))
  end

  -- The joined object: one `ld -r` of the objects (whole) and the libraries' members that are used.
  local joined = work .. "/luna_backend.o"
  local need = false
  local archive_stat = fs.stat(out)
  if not archive_stat then
    need = true
  else
    for _, file in ipairs(objects) do
      if fs.stat(file).mtime > archive_stat.mtime then need = true end
    end
  end
  if need then
    log("joining the backend (ld -r)")
    local cmd = { luna, "ld.lld", "-r", "-o", joined }
    for _, object in ipairs(objects) do cmd[#cmd + 1] = object end
    cmd[#cmd + 1] = "--start-group"
    for _, lib in ipairs(libs) do cmd[#cmd + 1] = lib end
    cmd[#cmd + 1] = "--end-group"
    local result, err = process.run(cmd, { stderr = "stdout" })
    if not result or not result.ok then error("backend: ld -r failed: " .. tostring(err or result.stdout), 0) end
    assert(fs.mkdir(dest, { parents = true }))
    fs.remove(out .. ".part")
    result, err = process.run({ luna, "ar", "rcs", out .. ".part", joined }, { stderr = "stdout" })
    if not result or not result.ok then error("backend: ar failed: " .. tostring(err or result.stdout), 0) end
    assert(fs.rename(out .. ".part", out))
    fs.remove(joined)
  end
  -- What luna links with it: libstdc++ (Alpine's LLVM is built with it) and what libLLVMSupport needs.
  for _, entry in ipairs({
    { dirs["libstdc++-dev"] .. "/usr/lib/libstdc++.a", "libstdc++.a" },
    { dirs["zlib-static"] .. "/usr/lib/libz.a", "libz.a" },
    { dirs["zstd-static"] .. "/usr/lib/libzstd.a", "libzstd.a" },
  }) do
    assert(fs.copy(entry[1], dest .. "/" .. entry[2], { overwrite = true }))
  end
  -- What `luna build` of luna checks (build.lua hashes nothing of 400 MB at every run): the archive's sha256.
  local made, marked = fs.stat(out), fs.stat("build/backend/" .. info.triple .. ".stamp")
  if not marked or marked.mtime < made.mtime then
    assert(fs.write("build/backend/" .. info.triple .. ".stamp", "libluna_backend.a " .. assert(sha256_of(out)) .. "\n",
      { atomic = true }))
  end
  log("%s ready (%d bytes)", out, made.size)
  return dest
end

return backend

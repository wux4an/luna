-- The backend made from LLVM's sources (internals/specs/release-pipeline.md, phase 5b), for the targets Alpine has no
-- packages for: macOS and Windows (MinGW). Everything backend.lua takes from `.apk` files is compiled here instead:
--
--   * LLVM's and Clang's libraries, the files the `luna` backend pulls from them (scripts/lib/backend_src_units.lua,
--     read from the pinned tree's CMake files by scripts/gen_backend_units.lua), with `luna c++ -target <triple>`
--     against the target bundle's libc++ (scripts/lib/libcxx.lua);
--   * the generated headers: llvm-tblgen and clang-tblgen are built for the machine that runs this, from the same
--     sources and Alpine's static libraries of that machine, and write what CMake's `tablegen()` lines ask for;
--     `config.h`, `llvm-config.h`, `Targets.def` and the like are the `.cmake` templates of the tree filled in here;
--   * LLD, luna's glue and the LLVM tools are compiled by backend.lua's own code, with these headers.
--
-- The result is `lib/luna/host/<triple>/libluna_backend.a`: one archive of every object (Mach-O's and COFF's linkers cannot
-- `-r`, and pull the members they need by themselves). The compiler is any luna; the host's packages give the generators' libraries.
local fs = require("@std.fs")
local process = require("@std.process")
local gens = require("scripts.lib.backend_src_units")
local units = require("scripts.lib.backend_units")
local stamp = require("scripts.lib.stamp")

local src = {}

local function truthy(value) return value ~= nil and value ~= false and tostring(value) ~= "" and tostring(value) ~= "0" end

---Fills a CMake `.cmake` or `.in` template the way `configure_file` does: `#cmakedefine`, `#cmakedefine01`, `${X}` and `@X@`.
---@param text string
---@param vars table<string, string|boolean|number>
---@return string
function src.configure(text, vars)
  local function expand(piece)
    piece = piece:gsub("%${([%w_]+)}", function(name) return tostring(vars[name] or "") end)
    return (piece:gsub("@([%w_]+)@", function(name) return tostring(vars[name] or "") end))
  end
  text = text:gsub("#cmakedefine01 ([%w_]+)", function(name)
    return "#define " .. name .. " " .. (truthy(vars[name]) and "1" or "0")
  end)
  text = text:gsub("#cmakedefine ([%w_]+)([^\n]*)", function(name, rest)
    if not truthy(vars[name]) then return "/* #undef " .. name .. " */" end
    return "#define " .. name .. expand(rest)
  end)
  return (expand(text))
end

local function parent(path) return path:match("^(.*)/[^/]*$") end

---Writes `text` to `path` unless it is there.
local function put(path, text)
  if fs.read(path) == text then return end
  assert(fs.mkdir(parent(path), { parents = true }))
  assert(fs.write(path, text))
end

local function must(cmd, what)
  local result, err = process.run(cmd, { stderr = "stdout" })
  if not result or not result.ok then
    error(("backend: %s failed: %s"):format(what, tostring(err or result.stdout)), 0)
  end
  return result.stdout
end

-- Targets luna builds code for (what cc1 can generate): `Targets.def` and its relatives list these.
local TARGETS = { "AArch64", "RISCV", "X86" }

---The settings of the headers CMake would write for a macOS build of LLVM and Clang.
local function config_vars(info, lock)
  local major, minor, patch = lock.version:match("^(%d+)%.(%d+)%.(%d+)")
  local list = {}
  for _, name in ipairs(TARGETS) do list[#list + 1] = name end
  local function enum(macro)
    local lines = {}
    for _, name in ipairs(list) do lines[#lines + 1] = ("%s(%s)"):format(macro, name) end
    return table.concat(lines, "\n")
  end
  local vars = {
    -- config.h
    BUG_REPORT_URL = "https://github.com/llvm/llvm-project/issues/",
    ENABLE_BACKTRACES = 1,
    ENABLE_CRASH_OVERRIDES = 1,
    HAVE_BACKTRACE = 1,
    BACKTRACE_HEADER = "execinfo.h",
    HAVE_DECL_ARC4RANDOM = 1,
    HAVE_DECL_FE_ALL_EXCEPT = 1,
    HAVE_DECL_FE_INEXACT = 1,
    HAVE_DLOPEN = 1,
    HAVE_FUTIMENS = 1,
    HAVE_FUTIMES = 1,
    HAVE_GETPAGESIZE = 1,
    HAVE_GETRUSAGE = 1,
    HAVE_ISATTY = 1,
    HAVE_LIBPTHREAD = 1,
    HAVE_PTHREAD_GETNAME_NP = 1,
    HAVE_PTHREAD_SETNAME_NP = 1,
    HAVE_MACH_MACH_H = 1,
    HAVE_MALLOC_MALLOC_H = 1,
    HAVE_MALLOC_ZONE_STATISTICS = 1,
    HAVE_POSIX_SPAWN = 1,
    HAVE_PREAD = 1,
    HAVE_PTHREAD_H = 1,
    HAVE_PTHREAD_MUTEX_LOCK = 1,
    HAVE_PTHREAD_RWLOCK_INIT = 1,
    HAVE_SBRK = 1,
    HAVE_SETENV = 1,
    HAVE_SIGALTSTACK = 1,
    HAVE_STRERROR_R = 1,
    HAVE_SYSCONF = 1,
    HAVE_SYS_MMAN_H = 1,
    HAVE_SYS_IOCTL_H = 1,
    HAVE_STRUCT_STAT_ST_MTIMESPEC_TV_NSEC = 1,
    HAVE_UNISTD_H = 1,
    HAVE_SYSEXITS_H = 1,
    LTDL_SHLIB_EXT = ".dylib",
    LLVM_PLUGIN_EXT = ".dylib",
    PACKAGE_BUGREPORT = "https://github.com/llvm/llvm-project/issues/",
    PACKAGE_NAME = "LLVM",
    PACKAGE_STRING = "LLVM " .. lock.version,
    PACKAGE_VERSION = lock.version,
    PACKAGE_VENDOR = "luna",
    LLVM_SUPPORT_XCODE_SIGNPOSTS = 0,
    -- llvm-config.h
    LLVM_DEFAULT_TARGET_TRIPLE = info.triple,
    LLVM_HOST_TRIPLE = info.triple,
    LLVM_ENABLE_THREADS = 1,
    LLVM_HAS_ATOMICS = 1,
    LLVM_NATIVE_ARCH = info.native,
    LLVM_NATIVE_ASMPARSER = 1,
    LLVM_NATIVE_ASMPRINTER = 1,
    LLVM_NATIVE_DISASSEMBLER = 1,
    LLVM_NATIVE_TARGET = 1,
    LLVM_NATIVE_TARGETINFO = 1,
    LLVM_NATIVE_TARGETMC = 1,
    LLVM_ON_UNIX = 1,
    LLVM_VERSION_MAJOR = major,
    LLVM_VERSION_MINOR = minor,
    LLVM_VERSION_PATCH = patch,
    -- (compression: luna links one zlib and one zstd, @std.compress's: the backend's calls resolve to them, and the
    -- Linux bundles' debug sections are compressed)
    LLVM_ENABLE_ZLIB = 1,
    LLVM_ENABLE_ZSTD = 1,
    HAVE_ZLIB_H = 1,
    HAVE_ZSTD_H = 1,
    -- abi-breaking.h
    LLVM_ENABLE_ABI_BREAKING_CHECKS = 0,
    LLVM_ENABLE_REVERSE_ITERATION = 0,
    -- Targets.def, AsmPrinters.def, ...
    LLVM_ENUM_TARGETS = enum("LLVM_TARGET"),
    LLVM_ENUM_ASM_PRINTERS = enum("LLVM_ASM_PRINTER"),
    LLVM_ENUM_ASM_PARSERS = enum("LLVM_ASM_PARSER"),
    LLVM_ENUM_DISASSEMBLERS = enum("LLVM_DISASSEMBLER"),
    LLVM_ENUM_EXEGESIS = "",
    LLVM_ENUM_TARGETMCAS = "",
    -- clang's config.h
    CLANG_DEFAULT_PIE_ON_LINUX = 0,
    CLANG_DEFAULT_LINKER = "",
    CLANG_DEFAULT_CXX_STDLIB = "",
    CLANG_DEFAULT_RTLIB = "",
    CLANG_DEFAULT_UNWINDLIB = "",
    CLANG_DEFAULT_OBJCOPY = "objcopy",
    CLANG_DEFAULT_OPENMP_RUNTIME = "libomp",
    CLANG_SYSTEMZ_DEFAULT_ARCH = "z196",
    CLANG_INSTALL_LIBDIR_BASENAME = "lib",
    CLANG_RESOURCE_DIR = "",
    C_INCLUDE_DIRS = "",
    DEFAULT_SYSROOT = "",
    GCC_INSTALL_PREFIX = "",
    CLANG_HAVE_RLIMITS = 1,
    CLANG_HAVE_DLFCN_H = 1,
    CLANG_HAVE_DLADDR = 1,
    ENABLE_X86_RELAX_RELOCATIONS = 1,
    PPC_LINUX_DEFAULT_IEEELONGDOUBLE = 0,
    CLANG_ENABLE_OBJC_REWRITER = 1,
    CLANG_ENABLE_STATIC_ANALYZER = 1,
    CLANG_SPAWN_CC1 = 0,
    CLANG_ENABLE_CIR = 0,
    -- Version.inc
    CLANG_VERSION = lock.version,
    CLANG_VERSION_MAJOR = major,
    CLANG_VERSION_MINOR = minor,
    CLANG_VERSION_PATCHLEVEL = patch,
    MAX_CLANG_ABI_COMPAT_VERSION = major,
  }
  if info.os == "windows" then
    -- MinGW: no POSIX layer (LLVM's Windows/*.inc files are chosen by `LLVM_ON_UNIX` being undefined), the system's
    -- own backtraces and psapi, forward slashes as CMake's MinGW build prefers them, and DLLs.
    for _, name in ipairs({ "HAVE_BACKTRACE", "HAVE_DECL_ARC4RANDOM", "HAVE_DLOPEN", "HAVE_FUTIMENS", "HAVE_FUTIMES",
      "HAVE_GETPAGESIZE", "HAVE_GETRUSAGE", "HAVE_ISATTY", "HAVE_LIBPTHREAD", "HAVE_PTHREAD_GETNAME_NP",
      "HAVE_PTHREAD_SETNAME_NP", "HAVE_MACH_MACH_H", "HAVE_MALLOC_MALLOC_H", "HAVE_MALLOC_ZONE_STATISTICS",
      "HAVE_POSIX_SPAWN", "HAVE_PREAD", "HAVE_PTHREAD_H", "HAVE_PTHREAD_MUTEX_LOCK", "HAVE_PTHREAD_RWLOCK_INIT",
      "HAVE_SBRK", "HAVE_SETENV", "HAVE_SIGALTSTACK", "HAVE_STRERROR_R", "HAVE_SYSCONF", "HAVE_SYS_MMAN_H",
      "HAVE_SYS_IOCTL_H", "HAVE_STRUCT_STAT_ST_MTIMESPEC_TV_NSEC", "HAVE_SYSEXITS_H", "CLANG_HAVE_RLIMITS",
      "CLANG_HAVE_DLFCN_H", "CLANG_HAVE_DLADDR", "LLVM_ON_UNIX" }) do
      vars[name] = nil
    end
    vars.ENABLE_BACKTRACES = 1
    vars.HAVE_LIBPSAPI = 1
    vars.LLVM_WINDOWS_PREFER_FORWARD_SLASH = 1
    vars.BACKTRACE_HEADER = "windows.h"
    vars.LTDL_SHLIB_EXT = ".dll"
    vars.LLVM_PLUGIN_EXT = ".dll"
  end
  for _, name in ipairs(TARGETS) do vars["LLVM_HAS_" .. name:upper() .. "_TARGET"] = 1 end
  -- (the native target's functions: `LLVMInitialize<Arch>AsmParser` and so on, from the template's `${LLVM_NATIVE_ARCH}`)
  return vars
end

---Writes the headers CMake generates from templates, into `gen/include`.
local function write_configs(source, gen, info, lock)
  local vars = config_vars(info, lock)
  local files = {
    { "llvm/include/llvm/Config/config.h.cmake", "llvm/Config/config.h" },
    { "llvm/include/llvm/Config/llvm-config.h.cmake", "llvm/Config/llvm-config.h" },
    { "llvm/include/llvm/Config/abi-breaking.h.cmake", "llvm/Config/abi-breaking.h" },
    { "llvm/include/llvm/Config/Targets.h.cmake", "llvm/Config/Targets.h" },
    { "llvm/include/llvm/Config/Targets.def.in", "llvm/Config/Targets.def" },
    { "llvm/include/llvm/Config/AsmPrinters.def.in", "llvm/Config/AsmPrinters.def" },
    { "llvm/include/llvm/Config/AsmParsers.def.in", "llvm/Config/AsmParsers.def" },
    { "llvm/include/llvm/Config/Disassemblers.def.in", "llvm/Config/Disassemblers.def" },
    { "llvm/include/llvm/Config/TargetExegesis.def.in", "llvm/Config/TargetExegesis.def" },
    { "llvm/include/llvm/Config/TargetMCAs.def.in", "llvm/Config/TargetMCAs.def" },
    { "clang/include/clang/Config/config.h.cmake", "clang/Config/config.h" },
    { "clang/include/clang/Basic/Version.inc.in", "clang/Basic/Version.inc" },
  }
  for _, entry in ipairs(files) do
    local text = assert(fs.read(source .. "/" .. entry[1]), entry[1])
    put(gen .. "/include/" .. entry[2], src.configure(text, vars))
  end
  -- (no repository revision: the build must not depend on one)
  put(gen .. "/include/VCSVersion.inc", "")
  put(gen .. "/include/llvm/Support/Extension.def", "")
  put(gen .. "/include/llvm/Support/VCSRevision.h", "#undef LLVM_REVISION\n#undef LLVM_REPOSITORY\n")
end

---Where the output of a CMake directory goes inside `gen/`: a public include directory is `include/<rest>`.
local function gen_dir(dir)
  return (dir:gsub("^llvm/include/", "include/"):gsub("^clang/include/", "include/"))
end

---The generators of the machine that runs the build: `{llvm = path, clang = path}`.
local function host_tools(backend, luna, lock, source, jobs)
  local arch = backend.host_arch()
  local triple = backend.ARCHS[arch].triple
  local dirs = backend.packages(lock, arch)
  local work = "build/backend/tools/" .. arch .. "/full"
  local inputs = lock.source.sha256 .. table.concat(gens.llvm_tblgen, ",") .. table.concat(gens.clang_tblgen, ",")
  local result = { llvm = work .. "/llvm-tblgen", clang = work .. "/clang-tblgen" }
  if fs.is_file(result.llvm) and fs.is_file(result.clang) and fs.read(work .. "/key") == inputs then return result end
  local lib = dirs["llvm22-static"] .. "/usr/lib/llvm22/lib"
  local clang_lib = dirs["clang22-static"] .. "/usr/lib/llvm22/lib"

  local function tool(name, dir, list, libs, extra_dirs)
    local base = backend.cxx_flags(triple, dirs)
    for _, flag in ipairs({ "-O1", "-I" .. source .. "/" .. dir }) do base[#base + 1] = flag end
    local job_list, objects = {}, {}
    for _, file in ipairs(list) do
      local object = backend.object_name(work .. "/obj-" .. name, file)
      job_list[#job_list + 1] = { source .. "/" .. dir .. "/" .. file, object }
      objects[#objects + 1] = object
    end
    backend.compile(luna, base, job_list, jobs)
    local cmd = { luna, "c++", "-target", triple }
    for _, object in ipairs(objects) do cmd[#cmd + 1] = object end
    for _, word in ipairs({ "-o", result[name:match("^(%a+)")], "-L" .. lib, "-L" .. clang_lib,
      "-L" .. dirs["libstdc++-dev"] .. "/usr/lib", "-L" .. dirs["zlib-static"] .. "/usr/lib",
      "-L" .. dirs["zstd-static"] .. "/usr/lib", "-Wl,--start-group" }) do
      cmd[#cmd + 1] = word
    end
    for _, name in ipairs(libs) do
      -- (a leading + : the whole archive, for the emitters that register themselves when their file loads)
      if name:sub(1, 1) == "+" then
        for _, word in ipairs({ "-Wl,--whole-archive", "-l" .. name:sub(2), "-Wl,--no-whole-archive" }) do
          cmd[#cmd + 1] = word
        end
      else
        cmd[#cmd + 1] = "-l" .. name
      end
    end
    for _, word in ipairs({ "-Wl,--end-group", "-l:libstdc++.a", "-lz", "-lzstd", "-lunwind" }) do cmd[#cmd + 1] = word end
    must(cmd, "linking " .. name)
  end
  tool("llvm-tblgen", "llvm/utils/TableGen", gens.llvm_tblgen,
    { "+LLVMTableGenCommon", "+LLVMTableGenBasic", "LLVMTableGen", "LLVMCodeGenTypes", "LLVMSupport", "LLVMDemangle",
      "LLVMTargetParser" })
  tool("clang-tblgen", "clang/utils/TableGen", gens.clang_tblgen,
    { "clangSupport", "LLVMTableGen", "LLVMSupport", "LLVMDemangle", "LLVMTargetParser" })
  put(work .. "/key", inputs)
  return result
end

---Runs every tablegen command of the data file: what `tablegen()` and `clang_tablegen()` do in CMake.
local function generate(backend, tools, source, gen, jobs, lock)
  local key = lock.source.sha256 .. "\n" .. stamp.sha256_file("scripts/lib/backend_src_units.lua") .. "\n"
    .. stamp.sha256_file(tools.llvm) .. stamp.sha256_file(tools.clang)
  if fs.read(gen .. "/tablegen.key") == key then return end
  fs.remove(gen .. "/tablegen.key")
  local list = gens.tablegen
  print(("backend: tablegen (%d files)"):format(#list))
  local ok, message = backend.parallel(list, jobs, function(entry)
    local out = gen .. "/" .. gen_dir(entry.dir) .. "/" .. entry.out
    assert(fs.mkdir(parent(out), { parents = true }))
    local td_dir = parent(source .. "/" .. entry.source)
    local cmd = { tools[entry.tool] }
    for _, arg in ipairs(entry.args) do cmd[#cmd + 1] = arg end
    for _, dir in ipairs({ td_dir, source .. "/llvm/include", source .. "/clang/include", source .. "/llvm/lib/Target" }) do
      cmd[#cmd + 1] = "-I"
      cmd[#cmd + 1] = dir
    end
    for _, dir in ipairs(entry.includes) do
      cmd[#cmd + 1] = "-I"
      cmd[#cmd + 1] = source .. "/" .. dir
    end
    for _, word in ipairs({ source .. "/" .. entry.source, "-o", out .. ".part" }) do cmd[#cmd + 1] = word end
    local result, err = process.run(cmd, { stderr = "stdout" })
    if not result or not result.ok then return nil, ("%s: %s"):format(entry.out, err or result.stdout) end
    assert(fs.rename(out .. ".part", out))
    return true
  end)
  if not ok then error("backend: tablegen failed: " .. tostring(message), 0) end
  put(gen .. "/tablegen.key", key)
end

---The flags LLVM's and Clang's files are compiled with.
local function lib_flags(info, source, gen, bundle)
  local flags = { "-target", info.triple, "-std=c++17", "-O2", "-DNDEBUG", "-w", "-fno-exceptions", "-D_GNU_SOURCE",
    "-D__STDC_CONSTANT_MACROS", "-D__STDC_FORMAT_MACROS", "-D__STDC_LIMIT_MACROS", "-I" .. source .. "/llvm/include",
    "-I" .. gen .. "/include", "-I" .. source .. "/clang/include", "-I" .. source .. "/third-party/siphash/include",
    "-I" .. source .. "/libunwind/include" }
  local root = assert(fs.absolute("."))
  flags[#flags + 1] = "-ffile-prefix-map=" .. root .. "=."
  flags[#flags + 1] = "-fdebug-compilation-dir=."
  if info.os == "windows" then
    -- (LLVM's WindowsSupport.h sets the rest: _WIN32_WINNT, NOMINMAX, WIN32_LEAN_AND_MEAN)
    for _, flag in ipairs({ "-D_CRT_SECURE_NO_WARNINGS", "-D_CRT_NONSTDC_NO_WARNINGS", "-D__USE_MINGW_ANSI_STDIO=0" }) do
      flags[#flags + 1] = flag
    end
  end
  return flags
end

---One C++ job per file of a library, with the include directories its place in the tree needs.
local function lib_jobs(info, source, gen, work)
  local jobs, by_lib = {}, {}
  for _, lib in ipairs(gens.libs) do
    local files = {}
    for _, file in ipairs(lib.files) do files[#files + 1] = file end
    if lib.name == "LLVMSupport" then
      -- BLAKE3's portable code only (its assembly is for ELF and Mach-O alike but not worth the trouble), and
      -- NEON on arm64
      if info.native == "AArch64" then files[#files + 1] = "BLAKE3/blake3_neon.c" end
      -- (the reader-writer lock: Linux's closure never pulled it, libc++ on macOS needs it)
      files[#files + 1] = "RWMutex.cpp"
      -- (Windows: llvm::sys::CompareAndSwap and MemoryFence are out of line there)
      if info.os == "windows" then files[#files + 1] = "Atomic.cpp" end
    end
    for _, file in ipairs(files) do
      local flags = { "-I" .. source .. "/" .. lib.dir, "-I" .. gen .. "/" .. gen_dir(lib.dir) }
      local target = lib.dir:match("^llvm/lib/Target/([^/]+)")
      if target then
        flags[#flags + 1] = "-I" .. source .. "/llvm/lib/Target/" .. target
        flags[#flags + 1] = "-I" .. gen .. "/llvm/lib/Target/" .. target
      end
      if lib.name == "LLVMSupport" then
        for _, define in ipairs({ "-DBLAKE3_NO_SSE2", "-DBLAKE3_NO_SSE41", "-DBLAKE3_NO_AVX2", "-DBLAKE3_NO_AVX512" }) do
          flags[#flags + 1] = define
        end
      end
      local salt
      if file == "Compression.cpp" or file == "CRC.cpp" then
        -- (zlib's and zstd's headers: the copies @std.compress links; the salt is what made the object before them)
        flags[#flags + 1] = "-Isrc/std/compress/deps/zlib"
        flags[#flags + 1] = "-Isrc/std/compress/deps/zstd"
        salt = "zlib+zstd"
      end
      local object = work .. "/libobj/" .. lib.name .. "/" .. file:gsub("/", "_"):gsub("%.%w+$", "") .. ".o"
      local job = { source .. "/" .. lib.dir .. "/" .. file, object, flags, salt }
      if file:match("%.c$") then job.triple = info.triple end
      jobs[#jobs + 1] = job
      by_lib[lib.name] = by_lib[lib.name] or {}
      table.insert(by_lib[lib.name], object)
    end
  end
  return jobs, by_lib
end

---Compiles the backend for `info` and writes lib/luna/host/<triple>/libluna_backend.a.
---@param backend table scripts/lib/backend.lua
---@param luna string
---@param lock table
---@param arch string the key of backend.ARCHS
---@param info table
---@param opts {jobs: integer, only?: string}
---@return string dir
function src.build(backend, luna, lock, arch, info, opts)
  local triple = info.triple
  local dest = "lib/luna/host/" .. triple
  local out = dest .. "/libluna_backend.a"
  local work = "build/backend/" .. triple
  local gen = work .. "/gen"
  local bundle = "lib/luna/targets/" .. triple
  local libcxx_archive = (info.os == "windows" and bundle .. "/lib" or bundle .. "/usr/lib") .. "/libc++.a"
  assert(fs.is_file(libcxx_archive),
    ("the %s bundle with libc++ is missing: run `luna task bundle -- %s`"):format(triple, triple))

  local source = backend.sources(lock, true)
  local tools = host_tools(backend, luna, lock, source, opts.jobs)
  write_configs(source, gen, info, lock)
  generate(backend, tools, source, gen, opts.jobs, lock)

  -- LLD's, luna's and the tools' files (backend.lua's own list), with these headers.
  local base = lib_flags(info, source, gen, bundle)
  local objects = {}
  if not opts.libs then
    local small_tblgen = backend.build_tblgen(luna, lock, source, backend.host_arch(), opts.jobs)
    -- (LLD's ELF driver reads compressed sections with zlib and zstd too)
    local with_compression = {}
    for _, flag in ipairs(base) do with_compression[#with_compression + 1] = flag end
    for _, flag in ipairs({ "-Isrc/std/compress/deps/zlib", "-Isrc/std/compress/deps/zstd" }) do
      with_compression[#with_compression + 1] = flag
    end
    objects = backend.compile_backend(luna, lock, info, source,
      { base = with_compression, llvm_include = source .. "/llvm/include" },
      small_tblgen, { jobs = opts.jobs, only = opts.only })
    if not objects then return dest end
  end

  -- The libraries.
  local jobs, by_lib = lib_jobs(info, source, gen, work)
  local key = table.concat(base, " ") ..
    "\n" .. lock.source.sha256 .. stamp.sha256_file("scripts/lib/backend_src_units.lua")
  if fs.read(work .. "/libobj/libs.key") ~= key then
    assert(fs.remove(work .. "/libobj", { recursive = true }))
    put(work .. "/libobj/libs.key", key)
  end
  if opts.libs then
    -- (to try the libraries: `luna task backend -- macos/arm64 --libs clang/lib/Basic/`)
    local picked = {}
    for _, job in ipairs(jobs) do
      if job[1]:find(opts.libs, 1, true) then picked[#picked + 1] = job end
    end
    backend.compile(luna, base, picked, opts.jobs)
    return dest
  end
  backend.compile(luna, base, jobs, opts.jobs)

  -- One archive of everything: luna's own objects and every library's.
  local all = {}
  for _, object in ipairs(objects) do all[#all + 1] = object end
  local names = {}
  for name in pairs(by_lib) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local list = by_lib[name]
    table.sort(list)
    for _, object in ipairs(list) do all[#all + 1] = object end
  end
  local newest = 0
  for _, file in ipairs(all) do newest = math.max(newest, fs.stat(file).mtime) end
  local made = fs.stat(out)
  if not made or made.mtime < newest then
    backend.log("archiving the backend (%d objects)", #all)
    assert(fs.mkdir(dest, { parents = true }))
    fs.remove(out .. ".part")
    local at = 1
    while at <= #all do
      local cmd = { luna, "ar", "qc", out .. ".part" }
      for i = at, math.min(at + 199, #all) do cmd[#cmd + 1] = all[i] end
      must(cmd, "ar")
      at = at + 200
    end
    must({ luna, "ar", "s", out .. ".part" }, "ar")
    assert(fs.rename(out .. ".part", out))
  end

  -- Clang's own headers (the compiler's, not the target's): any architecture's package has them.
  local headers = "lib/clang/22/include"
  if not fs.is_dir(headers) then
    local dirs = backend.packages(lock, backend.host_arch())
    assert(fs.mkdir("lib/clang/22", { parents = true }))
    assert(fs.copy(dirs["clang22-headers"] .. "/usr/lib/llvm22/lib/clang/22/include", headers, { recursive = true }))
  end
  made = fs.stat(out)
  local marked = fs.stat("build/backend/" .. triple .. ".stamp")
  if not marked or marked.mtime < made.mtime then
    assert(fs.write("build/backend/" .. triple .. ".stamp",
      "libluna_backend.a " .. assert(stamp.sha256_file(out)) .. "\n", { atomic = true }))
  end
  backend.log("%s ready (%d bytes)", out, made.size)
  return dest
end

src.lib_flags = lib_flags
src.lib_jobs = lib_jobs
src.write_configs = write_configs

return src

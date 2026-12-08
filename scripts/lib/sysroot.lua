-- The target bundles of Windows and macOS (internals/specs/release-pipeline.md, phase 3b), made the way Zig makes
-- the files it ships for those systems, adapted to luna's model (a bundle is lib/luna/targets/<triple>/ with a
-- standard sysroot layout and a luna.cfg):
--
--   * Windows (x86_64-windows-gnu): mingw-w64's headers, its CRT and libmingwex sources (the lists are read from Zig's
--     own `src/libs/mingw.zig`) compiled by luna into crt2.o, dllcrt2.o and libmingw32.a, and the import libraries of the
--     system DLLs, made from mingw-w64's `.def` files (preprocessed by luna cc when they are `.def.in`) by `luna dlltool`.
--     The C runtime is the UCRT's (api-ms-win-crt-*), as Zig links it, merged into libmsvcrt.a.
--   * macOS (aarch64-apple-darwin, x86_64-apple-darwin): the macOS headers and the `libSystem.tbd` text stub Zig keeps,
--     which LLD's Mach-O driver links against; the binary is libSystem's, dynamic, and everything else static.
--   * both: compiler-rt's builtins, compiled from the pinned LLVM sources for the target.
--
-- Everything is a pinned download (scripts/sysroot.lock and backend.lock, sha256) and the work is done by a luna
-- given to it: `luna task bundle -- <triple>`. No C++ runtime is made for these targets yet: programs are C, which
-- is all luna's runtime and @std need.
local archive = require("@std.archive")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local backend = require("scripts.lib.backend")
local libcxx = require("scripts.lib.libcxx")
local stamp = require("scripts.lib.stamp")

local sysroot = {}

local CLANG_MAJOR = 22

---The bundles this module makes, by the normalized triple (what `--target=` becomes in luna cc).
sysroot.TARGETS = {
  ["x86_64-unknown-windows-gnu"] = {
    os = "windows",
    arch = "x86_64",
    target = "windows/amd64",
    defs = "lib64",
    machine = "i386:x86-64",
  },
  ["aarch64-apple-darwin"] = { os = "macos", arch = "aarch64", target = "macos/arm64" },
  ["x86_64-apple-darwin"] = { os = "macos", arch = "x86_64", target = "macos/amd64" },
}

---Does the name (a triple as people write it) name one of them? -> the normalized triple | nil
---@param name string
---@return string?
function sysroot.triple(name)
  local aliases = {
    ["x86_64-windows-gnu"] = "x86_64-unknown-windows-gnu",
    ["x86_64-w64-mingw32"] = "x86_64-unknown-windows-gnu",
    ["x86_64-macos"] = "x86_64-apple-darwin",
    ["aarch64-macos"] = "aarch64-apple-darwin",
  }
  name = aliases[name] or name
  return sysroot.TARGETS[name] and name or nil
end

local function log(...) print("sysroot: " .. string.format(...)) end

local function fields(line)
  local list = {}
  for field in line:gsub("#.*", ""):gmatch("%S+") do list[#list + 1] = field end
  return list
end

---scripts/sysroot.lock -> `{zig = {url, sha256}}`.
local function lock()
  local result = {}
  for line in assert(fs.lines("scripts/sysroot.lock")) do
    local f = fields(line)
    if f[1] == "zig-src" then result.zig = { url = f[2], sha256 = f[3] } end
  end
  assert(result.zig, "scripts/sysroot.lock is incomplete")
  return result
end

---Zig's tree (the parts luna uses), extracted once.
local ZIG_PREFIXES = {
  "lib/libc/include/any-windows-any/", "lib/libc/include/any-macos-any/", "lib/libc/darwin/", "lib/libc/mingw/",
  "src/libs/mingw.zig", "LICENSE",
}

local function zig_sources(pins)
  local file = ".downloads/zig-0.15.1.tar.gz"
  local dest = "build/sysroot/zig"
  local key = pins.zig.sha256 .. "\n" .. table.concat(ZIG_PREFIXES, "\n")
  if fs.read(dest .. "/.key") == key then return dest end
  backend.download(pins.zig.url, pins.zig.sha256, file, "Zig's sources")
  assert(fs.remove(dest, { recursive = true }))
  log("unpacking Zig's libc files")
  assert(archive.extract(file, dest, {
    strip = 1,
    max = false,
    entries = false,
    filter = function(item)
      for _, prefix in ipairs(ZIG_PREFIXES) do
        if item.name:sub(1, #prefix) == prefix then return true end
      end
      return false
    end,
  }))
  assert(fs.write(dest .. "/.key", key))
  return dest
end

local function run(cmd, what)
  local result, err = process.run(cmd, { stderr = "stdout" })
  if not result or not result.ok then
    error(("sysroot: %s failed: %s"):format(what or cmd[2], tostring(err or result.stdout)), 0)
  end
  return result.stdout
end

local function parent(path) return path:match("^(.*)/[^/]*$") end

---A Zig source array (`const name = [_][]const u8{ "a" ++ path.sep_str ++ "b.c", ... }`) -> {"a/b.c", ...}.
local function zig_list(text, name)
  local body = assert(text:match("const " .. name .. " = %[_%]%[%]const u8{(.-)\n};"), "no " .. name .. " in mingw.zig")
  local list = {}
  for line in body:gmatch("[^\n]+") do
    line = line:gsub("//.*", "")
    if line:find('"') then
      local parts = {}
      for piece in line:gmatch('"([^"]*)"') do parts[#parts + 1] = piece end
      list[#list + 1] = table.concat(parts, "/")
    end
  end
  return list
end

---The .c files of a `set(NAME ...)` block of compiler-rt's CMake list.
local function cmake_list(text, name)
  local body = assert(text:match("\nset%(" .. name .. "\n(.-)\n%s*%)"), "no " .. name .. " in builtins' CMakeLists.txt")
  local list = {}
  for word in body:gmatch("[%w_/%.]+") do
    if word:match("%.c$") or word:match("%.S$") then list[#list + 1] = word end
  end
  return list
end

---Compiles every file of `jobs` ({source, object, flags}) with `luna cc`, n at a time.
local function compile(luna, triple, jobs, n)
  local ok, message = backend.parallel(jobs, n, function(job)
    assert(fs.mkdir(parent(job[2]), { parents = true }))
    local driver = job[1]:match("%.cpp$") and "c++" or "cc"
    local cmd = { luna, driver, "--target=" .. triple, "-O2", "-w", "-c", job[1], "-o", job[2] }
    for _, flag in ipairs(job[3] or {}) do cmd[#cmd + 1] = flag end
    local result, err = process.run(cmd, { stderr = "stdout" })
    if not result or not result.ok then return nil, ("%s: %s"):format(job[1], err or result.stdout) end
    return true
  end)
  if not ok then error("sysroot: compilation failed: " .. tostring(message), 0) end
end

local function make_archive(luna, out, objects)
  fs.remove(out)
  assert(fs.mkdir(parent(out), { parents = true }))
  if #objects == 0 then
    -- (an empty archive: the linker finds the name it asks for with nothing in it)
    assert(fs.write(out, "!<arch>\n"))
    return
  end
  table.sort(objects)
  -- (in groups: a command line of a thousand objects is long)
  local at = 1
  while at <= #objects do
    local cmd = { luna, "ar", "qc", out }
    for i = at, math.min(at + 199, #objects) do cmd[#cmd + 1] = objects[i] end
    run(cmd, "ar")
    at = at + 200
  end
  run({ luna, "ar", "s", out }, "ar")
end

local function copy_tree(from, to)
  assert(fs.remove(to, { recursive = true }))
  assert(fs.mkdir(parent(to), { parents = true }))
  assert(fs.copy(from, to, { recursive = true }))
end

---compiler-rt's builtins for the target, from the pinned LLVM sources.
local function builtins(luna, triple, info, work, out, jobs)
  local source = backend.sources(backend.lock())
  local dir = source .. "/compiler-rt/lib/builtins"
  local cmake = assert(fs.read(dir .. "/CMakeLists.txt"))
  local list = cmake_list(cmake, "GENERIC_SOURCES")
  for _, file in ipairs(cmake_list(cmake, "GENERIC_TF_SOURCES")) do list[#list + 1] = file end
  -- (emutls.c and enable_execute_stack.c are in a conditional of the list: neither target needs them)
  for _, extra in ipairs({ "eprintf.c", "atomic.c", "clear_cache.c" }) do list[#list + 1] = extra end
  if info.os == "macos" then
    for _, extra in ipairs({ "atomic_flag_clear.c", "atomic_flag_clear_explicit.c", "atomic_flag_test_and_set.c",
      "atomic_flag_test_and_set_explicit.c", "atomic_signal_fence.c", "atomic_thread_fence.c" }) do
      list[#list + 1] = extra
    end
  end
  if info.arch == "x86_64" then
    for _, extra in ipairs({ "cpu_model/x86.c", "i386/fp_mode.c", "x86_64/floatdidf.c", "x86_64/floatdisf.c",
      "x86_64/floatdixf.c" }) do
      list[#list + 1] = extra
    end
    for _, file in ipairs(cmake_list(cmake, "x86_80_BIT_SOURCES")) do list[#list + 1] = file end
    if info.os == "windows" then
      list[#list + 1] = "x86_64/chkstk.S"
    else
      for _, extra in ipairs({ "x86_64/floatundidf.S", "x86_64/floatundisf.S", "x86_64/floatundixf.S" }) do
        list[#list + 1] = extra
      end
    end
  elseif info.arch == "aarch64" then
    for _, extra in ipairs({ "cpu_model/aarch64.c", "aarch64/fp_mode.c" }) do list[#list + 1] = extra end
  end
  local seen, jobs_list, objects = {}, {}, {}
  for _, file in ipairs(list) do
    if not seen[file] and fs.is_file(dir .. "/" .. file) then
      seen[file] = true
      local object = work .. "/builtins/" .. file:gsub("/", "_") .. ".o"
      jobs_list[#jobs_list + 1] = { dir .. "/" .. file, object, { "-I" .. dir, "-fvisibility=hidden",
        "-DVISIBILITY_HIDDEN",
        "-fno-builtin", "-ffreestanding", "-DCRT_HAS_128BIT" } }
      objects[#objects + 1] = object
    end
  end
  log("compiler-rt builtins for %s (%d files)", triple, #jobs_list)
  compile(luna, triple, jobs_list, jobs)
  make_archive(luna, out, objects)
end

local NOTICE = {
  windows = [[
This bundle is made of:

  * mingw-w64 (headers, CRT and libmingwex sources, import library definitions): the files of lib/libc/mingw
    and lib/libc/include/any-windows-any of Zig 0.15.1's source tree (scripts/sysroot.lock). mingw-w64 is
    free software: its files are public domain, ZPL-2.1 or BSD-style licensed, one per file; winpthreads
    is MIT licensed; gdtoa is a permissive BSD-like license. See COPYING.MinGW-w64 in this directory.
  * compiler-rt's builtins, compiled from LLVM's sources (Apache-2.0 with LLVM exceptions).
]],
  macos = [[
This bundle is made of:

  * the macOS headers (include/) and libSystem's text stub (lib/libSystem.tbd) that Zig 0.15.1 ships in
    lib/libc/include/any-macos-any and lib/libc/darwin (scripts/sysroot.lock). The headers come from Apple's
    open source releases and are under Apple's Public Source License 2.0 (APSL), BSD or MIT licenses, each
    file saying which in its own header; libSystem.tbd lists symbol names only.
  * compiler-rt's builtins, compiled from LLVM's sources (Apache-2.0 with LLVM exceptions).
]],
}

local function write_cfg(bundle, info)
  local lines = {
    "--sysroot=<CFGDIR>",
    "-resource-dir=<CFGDIR>/../../../clang/" .. CLANG_MAJOR,
    "-rtlib=compiler-rt",
    "-fuse-ld=lld",
    "--ld-path=/proc/self/exe",
  }
  if info.os == "windows" then
    -- (libc++.a holds libc++abi and libunwind: the driver links only -lc++)
    for _, line in ipairs({ "-static", "-unwindlib=none", "-stdlib=libc++", "-D__MSVCRT_VERSION__=0xE00",
      "-D__USE_MINGW_ANSI_STDIO=0" }) do
      lines[#lines + 1] = line
    end
  else
    for _, line in ipairs({ "-mmacos-version-min=11.0", "-Wl,<CFGDIR>/lib/libclang_rt.builtins.a" }) do
      lines[#lines + 1] = line
    end
  end
  assert(fs.write(bundle .. "/luna.cfg", table.concat(lines, "\n") .. "\n"))
end

---The import libraries of Windows' DLLs: `lib/lib<name>.a` of each `.def` mingw-w64 has for the architecture.
local WINDOWS_LIBS = {
  "kernel32", "user32", "advapi32", "shell32", "ntdll", "ws2_32", "mswsock", "iphlpapi", "bcrypt", "crypt32", "secur32",
  "ole32", "oleaut32", "shlwapi", "userenv", "psapi", "winmm", "dbghelp", "gdi32", "comdlg32", "comctl32", "version",
  "setupapi", "rpcrt4", "ncrypt", "netapi32", "mpr", "wtsapi32", "uuid", "cfgmgr32", "powrprof", "wininet", "winhttp",
  "dnsapi", "ucrtbase", "synchronization", "api-ms-win-core-synch-l1-2-0",
}
-- The C runtime's DLLs, merged into libmsvcrt.a (what clang's MinGW driver links as the C runtime: here it is the UCRT's,
-- as Zig links it).
local UCRT_LIBS = {
  "api-ms-win-crt-conio-l1-1-0", "api-ms-win-crt-convert-l1-1-0", "api-ms-win-crt-environment-l1-1-0",
  "api-ms-win-crt-filesystem-l1-1-0", "api-ms-win-crt-heap-l1-1-0", "api-ms-win-crt-locale-l1-1-0",
  "api-ms-win-crt-math-l1-1-0", "api-ms-win-crt-multibyte-l1-1-0", "api-ms-win-crt-private-l1-1-0",
  "api-ms-win-crt-process-l1-1-0", "api-ms-win-crt-runtime-l1-1-0", "api-ms-win-crt-stdio-l1-1-0",
  "api-ms-win-crt-string-l1-1-0", "api-ms-win-crt-time-l1-1-0", "api-ms-win-crt-utility-l1-1-0",
}

local function import_lib(luna, triple, info, mingw, work, name, out)
  local def
  for _, candidate in ipairs({ mingw .. "/" .. info.defs .. "/" .. name .. ".def", mingw .. "/lib-common/" .. name .. ".def" }) do
    if fs.is_file(candidate) then
      def = candidate
      break
    end
  end
  local prepared = work .. "/defs/" .. name .. ".def"
  assert(fs.mkdir(work .. "/defs", { parents = true }))
  if def then
    assert(fs.copy(def, prepared, { overwrite = true }))
  elseif fs.is_file(mingw .. "/lib-common/" .. name .. ".def.in") then
    local text = run({ luna, "cc", "--target=" .. triple, "-E", "-P", "-w", "-x", "c", "-I" .. mingw .. "/def-include",
      mingw .. "/lib-common/" .. name .. ".def.in" }, "preprocessing " .. name .. ".def.in")
    assert(fs.write(prepared, text))
  else
    return nil
  end
  if info.arch == "x86_64" then
    -- (64-bit Windows has no stdcall decoration, but some `.def.in` files (ws2_32's) spell `send@16`)
    local text = assert(fs.read(prepared))
    local plain = text:gsub("\n([%w_%.%$%?]+)@%d+", "\n%1")
    if plain ~= text then assert(fs.write(prepared, plain)) end
  end
  fs.remove(out)
  run({ luna, "dlltool", "-m", info.machine, "-k", "-d", prepared, "-l", out }, "dlltool " .. name)
  return out
end

local function windows(luna, triple, info, bundle, work, zig, jobs)
  local mingw = zig .. "/lib/libc/mingw"
  assert(fs.remove(bundle .. "/include", { recursive = true }))
  log("mingw-w64's headers")
  assert(fs.copy(zig .. "/lib/libc/include/any-windows-any", bundle .. "/include", { recursive = true }))
  assert(fs.copy(mingw .. "/COPYING", bundle .. "/COPYING.MinGW-w64", { overwrite = true }))
  local lib = bundle .. "/lib"
  assert(fs.mkdir(lib, { parents = true }))

  local zig_text = assert(fs.read(zig .. "/src/libs/mingw.zig"))
  local crt_flags = { "-std=gnu11", "-D__USE_MINGW_ANSI_STDIO=0", "-D__MSVCRT_VERSION__=0x700", "-D_CRTBLD",
    "-D_SYSCRT=1", "-D_WIN32_WINNT=0x0f00", "-DCRTDLL=1", "-DHAVE_CONFIG_H", "-I" .. mingw .. "/include",
    "-isystem", bundle .. "/include" }
  local pthread_flags = { "-std=gnu11", "-D__USE_MINGW_ANSI_STDIO=0", "-DIN_WINPTHREAD", "-Wno-unknown-warning-option",
    "-isystem", bundle .. "/include" }

  local list = zig_list(zig_text, "mingw32_generic_src")
  for _, file in ipairs(zig_list(zig_text, "mingw32_x86_src")) do list[#list + 1] = file end
  local job_list, objects = {}, {}
  for _, file in ipairs(list) do
    local object = work .. "/mingw32/" .. file:gsub("/", "_") .. ".o"
    job_list[#job_list + 1] = { mingw .. "/" .. file, object, crt_flags }
    objects[#objects + 1] = object
  end
  for _, file in ipairs(zig_list(zig_text, "mingw32_winpthreads_src")) do
    local object = work .. "/mingw32/" .. file:gsub("/", "_") .. ".o"
    job_list[#job_list + 1] = { mingw .. "/" .. file, object, pthread_flags }
    objects[#objects + 1] = object
  end
  log("mingw-w64's CRT (%d files)", #job_list)
  compile(luna, triple, job_list, jobs)
  make_archive(luna, lib .. "/libmingw32.a", objects)
  -- (what clang asks for by name and libmingw32.a already holds)
  for _, name in ipairs({ "libmoldname.a", "libmingwex.a" }) do make_archive(luna, lib .. "/" .. name, {}) end

  -- The start files.
  local startup = {
    { "crtexe.c", "crt2.o" },
    { "crtdll.c", "dllcrt2.o" },
  }
  local startup_jobs = {}
  for _, entry in ipairs(startup) do
    startup_jobs[#startup_jobs + 1] = { mingw .. "/crt/" .. entry[1], lib .. "/" .. entry[2], crt_flags }
  end
  assert(fs.write(work .. "/empty.c", ""))
  -- (crtbegin.o and crtend.o are gcc's: nothing of them is needed with LLD)
  for _, name in ipairs({ "crtbegin.o", "crtend.o" }) do
    startup_jobs[#startup_jobs + 1] = { work .. "/empty.c", lib .. "/" .. name, {} }
  end
  compile(luna, triple, startup_jobs, jobs)

  -- The import libraries.
  log("import libraries")
  local made = 0
  for _, name in ipairs(WINDOWS_LIBS) do
    if import_lib(luna, triple, info, mingw, work, name, lib .. "/lib" .. name .. ".a") then made = made + 1 end
  end
  local ucrt = {}
  for _, name in ipairs(UCRT_LIBS) do
    local out = work .. "/ucrt/lib" .. name .. ".a"
    assert(fs.mkdir(work .. "/ucrt", { parents = true }))
    if import_lib(luna, triple, info, mingw, work, name, out) then ucrt[#ucrt + 1] = out end
  end
  fs.remove(lib .. "/libmsvcrt.a")
  local cmd = { luna, "ar", "qcL", lib .. "/libmsvcrt.a" }
  for _, file in ipairs(ucrt) do cmd[#cmd + 1] = file end
  run(cmd, "merging the C runtime's import libraries")
  run({ luna, "ar", "s", lib .. "/libmsvcrt.a" }, "ar")
  log("%d import libraries and libmsvcrt.a (the UCRT, %d DLLs)", made, #ucrt)

  -- compiler-rt, where the driver looks for a target's runtimes.
  builtins(luna, triple, info, work, ("lib/clang/%d/lib/%s/libclang_rt.builtins.a"):format(CLANG_MAJOR, triple), jobs)

  -- libc++, libc++abi and libunwind (SEH exceptions), compiled from the pinned LLVM sources: Windows programs and luna's
  -- backend are C++.
  libcxx.build(luna, triple, bundle, work, jobs, { compile = compile, archive = make_archive }, info)
end

local function macos(luna, triple, info, bundle, work, zig, jobs)
  assert(fs.remove(bundle .. "/usr", { recursive = true }))
  log("the macOS headers and libSystem's stub")
  assert(fs.mkdir(bundle .. "/usr/lib", { parents = true }))
  assert(fs.copy(zig .. "/lib/libc/include/any-macos-any", bundle .. "/usr/include", { recursive = true }))
  assert(fs.copy(zig .. "/lib/libc/darwin/libSystem.tbd", bundle .. "/usr/lib/libSystem.tbd", { overwrite = true }))
  -- compiler-rt's builtins, which luna.cfg gives the linker by path (an architecture each: the resource directory is shared).
  builtins(luna, triple, info, work, bundle .. "/lib/libclang_rt.builtins.a", jobs)
  -- libc++ and libc++abi, compiled from the pinned LLVM sources: macOS programs and luna's backend are C++.
  libcxx.build(luna, triple, bundle, work, jobs, { compile = compile, archive = make_archive }, info)
end

---Makes `lib/luna/targets/<triple>/` (and the compiler-rt of the target) with the compiler `luna`.
---@param triple string normalized (a key of sysroot.TARGETS)
---@param opts? {luna?: string, jobs?: integer}
---@return string bundle its directory
function sysroot.build(triple, opts)
  opts = opts or {}
  local info = assert(sysroot.TARGETS[triple], "unsupported target " .. tostring(triple))
  local luna = assert(fs.absolute(opts.luna or env.get("LUNA") or env.executable()))
  local jobs = opts.jobs or tonumber(env.get("LUNA_JOBS")) or 2
  local bundle = "lib/luna/targets/" .. triple
  local pins = lock()
  -- The stamp: the pins and this script (the tools it drives are luna's).
  local sum = stamp.sha256_file("scripts/sysroot.lock") .. stamp.sha256_file("scripts/lib/sysroot.lua")
    .. stamp.sha256_file("scripts/backend.lock") .. stamp.sha256_file("scripts/lib/libcxx.lua")
  if fs.read(bundle .. "/.complete") == sum then
    log("%s is current", triple)
    return bundle
  end
  local zig = zig_sources(pins)
  local work = "build/sysroot/" .. triple
  assert(fs.remove(work, { recursive = true }))
  assert(fs.mkdir(bundle, { parents = true }))
  fs.remove(bundle .. "/.complete")
  write_cfg(bundle, info)
  if info.os == "windows" then
    windows(luna, triple, info, bundle, work, zig, jobs)
  else
    macos(luna, triple, info, bundle, work, zig, jobs)
  end
  assert(fs.write(bundle .. "/NOTICE", NOTICE[info.os]))
  assert(fs.write(bundle .. "/.packages", ("zig-src %s\n"):format(pins.zig.sha256)))
  assert(fs.write(bundle .. "/.complete", sum))
  log("done: %s", bundle)
  return bundle
end

return sysroot

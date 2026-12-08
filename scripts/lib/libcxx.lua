-- libc++ and libc++abi for the macOS and Windows bundles (internals/specs/release-pipeline.md, phase 5b): compiled by luna
-- from the pinned LLVM sources the way Zig builds them for its targets, because the backend and the programs luna builds
-- for those systems are C++. What goes into a macOS bundle:
--
--   usr/include/c++/v1/   libc++'s headers, its generated `__config_site` and `__assertion_handler`, libc++abi's `cxxabi.h`
--   usr/include/          libunwind's headers (`unwind.h`: the unwinder itself is libSystem's, as on every macOS)
--   usr/lib/libc++.a      libc++ and libc++abi in one archive (the driver links only `-lc++`, as on the Linux bundles)
--
-- and a Windows (MinGW) one, which has no `usr/` and no system unwinder (SEH exceptions need libunwind's Unwind-seh.cpp), so
-- libunwind's sources are in the archive too and libc++ takes Windows' thread API:
--
--   include/c++/v1/, include/   as above
--   lib/libc++.a                libc++, libc++abi and libunwind
local fs = require("@std.fs")
local backend = require("scripts.lib.backend")

local libcxx = {}

---The generated header of libc++'s build options (what `__config_site.in` becomes with the choices luna makes: threads,
---the filesystem and locales on, the pthread API, no vendor availability annotations, the serial parallel algorithms).
local CONFIG_SITE_TEMPLATE = [[
#ifndef _LIBCPP___CONFIG_SITE
#define _LIBCPP___CONFIG_SITE

#define _LIBCPP_ABI_VERSION 1
#define _LIBCPP_ABI_NAMESPACE __1
#define _LIBCPP_ABI_FORCE_ITANIUM 0
#define _LIBCPP_ABI_FORCE_MICROSOFT 0
#define _LIBCPP_HAS_THREADS 1
#define _LIBCPP_HAS_MONOTONIC_CLOCK 1
#define _LIBCPP_HAS_TERMINAL 1
#define _LIBCPP_HAS_MUSL_LIBC 0
#define _LIBCPP_HAS_THREAD_API_PTHREAD @PTHREAD@
#define _LIBCPP_HAS_THREAD_API_EXTERNAL 0
#define _LIBCPP_HAS_THREAD_API_WIN32 @WIN32@
#define _LIBCPP_HAS_THREAD_API_C11 0
#define _LIBCPP_HAS_VENDOR_AVAILABILITY_ANNOTATIONS 0
#define _LIBCPP_HAS_FILESYSTEM 1
#define _LIBCPP_HAS_RANDOM_DEVICE 1
#define _LIBCPP_HAS_LOCALIZATION 1
#define _LIBCPP_HAS_UNICODE 1
#define _LIBCPP_HAS_WIDE_CHARACTERS 1
#define _LIBCPP_HAS_TIME_ZONE_DATABASE 0
#define _LIBCPP_INSTRUMENTED_WITH_ASAN 0
#define _LIBCPP_PSTL_BACKEND_SERIAL
#define _LIBCPP_HARDENING_MODE_DEFAULT _LIBCPP_HARDENING_MODE_NONE
#define _LIBCPP_ASSERTION_SEMANTIC_DEFAULT _LIBCPP_ASSERTION_SEMANTIC_IGNORE
#define _LIBCPP_LIBC_PICOLIBC 0
#define _LIBCPP_LIBC_NEWLIB 0

@EXTRA@
#endif // _LIBCPP___CONFIG_SITE
]]

---The `__config_site` of a system's bundle (a static library: no dllimport and dllexport on Windows).
local function config_site(info)
  local windows = info.os == "windows"
  return (CONFIG_SITE_TEMPLATE:gsub("@(%w+)@", {
    PTHREAD = windows and "0" or "1",
    WIN32 = windows and "1" or "0",
    EXTRA = windows and "#define _LIBCPP_DISABLE_VISIBILITY_ANNOTATIONS\n" or "",
  }))
end

---Where a bundle keeps its headers and libraries: macOS under `usr/`, Windows' MinGW layout without it.
local function layout(bundle, info)
  local root = info.os == "windows" and bundle or bundle .. "/usr"
  return { include = root .. "/include", lib = root .. "/lib" }
end

---The sources of libc++ (the top-level files of libcxx/src, its filesystem and ryu directories; `new.cpp` and
---`int128_builtins.cpp` stay out: libc++abi defines the allocation functions and compiler-rt the 128-bit builtins) and of
---libc++abi (with exceptions; Itanium unwinding through libSystem's unwinder on macOS, libunwind's on Windows). Windows
---adds libc++'s own support files (its thread API and locale) and libunwind's sources.
local function sources(source, info)
  local list = {}
  local patterns = { "libcxx/src/*.cpp", "libcxx/src/filesystem/*.cpp", "libcxx/src/ryu/*.cpp", "libcxxabi/src/*.cpp" }
  if info.os == "windows" then patterns[#patterns + 1] = "libcxx/src/support/win32/*.cpp" end
  for _, pattern in ipairs(patterns) do
    local found = assert(fs.glob(source .. "/" .. pattern))
    table.sort(found)
    for _, file in ipairs(found) do
      local name = file:match("[^/]+$")
      if name ~= "new.cpp" and name ~= "int128_builtins.cpp" and name ~= "cxa_noexception.cpp" then
        list[#list + 1] = file
      end
    end
  end
  if info.os == "windows" then
    for _, name in ipairs({ "libunwind.cpp", "Unwind-seh.cpp", "UnwindLevel1.c", "UnwindLevel1-gcc-ext.c",
      "Unwind-sjlj.c", "UnwindRegistersRestore.S", "UnwindRegistersSave.S" }) do
      list[#list + 1] = source .. "/libunwind/src/" .. name
    end
  end
  return list
end

---Installs libc++'s headers, and libunwind's, into the bundle.
local function install_headers(source, bundle, info)
  local where = layout(bundle, info)
  local dest = where.include .. "/c++/v1"
  assert(fs.remove(dest, { recursive = true }))
  assert(fs.mkdir(dest:match("^(.*)/[^/]*$"), { parents = true }))
  assert(fs.copy(source .. "/libcxx/include", dest, { recursive = true }))
  -- (the build's own files are not headers)
  for _, name in ipairs({ "CMakeLists.txt", "module.modulemap.in", "libcxx.imp", "__config_site.in" }) do
    fs.remove(dest .. "/" .. name)
  end
  assert(fs.copy(source .. "/libcxx/vendor/llvm/default_assertion_handler.in", dest .. "/__assertion_handler",
    { overwrite = true }))
  assert(fs.write(dest .. "/__config_site", config_site(info)))
  for _, name in ipairs({ "cxxabi.h", "__cxxabi_config.h" }) do
    assert(fs.copy(source .. "/libcxxabi/include/" .. name, dest .. "/" .. name, { overwrite = true }))
  end
  for _, name in ipairs({ "unwind.h", "__libunwind_config.h", "libunwind.h", "unwind_arm_ehabi.h", "unwind_itanium.h" }) do
    assert(fs.copy(source .. "/libunwind/include/" .. name, where.include .. "/" .. name, { overwrite = true }))
  end
end

---Builds libc++ for `triple` into `bundle`, with the compiler `luna`.
---@param luna string
---@param triple string
---@param bundle string
---@param work string a scratch directory
---@param jobs integer
---@param helpers {compile: function, archive: function} sysroot.lua's own (jobs of `{source, object, flags}`)
---@param info? {os: string} the target (macOS by default)
function libcxx.build(luna, triple, bundle, work, jobs, helpers, info)
  info = info or { os = "macos" }
  local source = backend.sources(backend.lock(), true)
  install_headers(source, bundle, info)
  local where = layout(bundle, info)
  local common = { "-std=c++23", "-nostdinc++", "-isystem", where.include .. "/c++/v1",
    "-I" .. source .. "/libcxx/src", "-I" .. source .. "/libc", "-DNDEBUG",
    "-D_LIBCPP_BUILDING_LIBRARY", "-DLIBCXX_BUILDING_LIBCXXABI", "-D_LIBCPP_DISABLE_NEW_DELETE_DEFINITIONS",
    "-fvisibility=hidden", "-fvisibility-inlines-hidden", "-faligned-allocation", "-funwind-tables",
    "-ffile-prefix-map=" .. assert(fs.absolute(".")) .. "=.", "-fdebug-compilation-dir=." }
  local abi = { "-D_LIBCXXABI_BUILDING_LIBRARY", "-D_LIBCXXABI_DISABLE_VISIBILITY_ANNOTATIONS" }
  -- libunwind: no C++ exceptions of its own, and its C files must not be marked nounwind (they unwind)
  local unwind = { "-D_LIBUNWIND_IS_NATIVE_ONLY", "-D_LIBUNWIND_DISABLE_VISIBILITY_ANNOTATIONS", "-fstrict-aliasing",
    "-funwind-tables", "-I" .. source .. "/libunwind/include", "-ffile-prefix-map=" .. assert(fs.absolute(".")) .. "=.",
    "-fdebug-compilation-dir=." }
  local jobs_list, objects = {}, {}
  for _, file in ipairs(sources(source, info)) do
    local object = work .. "/libcxx/" .. file:sub(#source + 2):gsub("/", "_") .. ".o"
    local job_flags = {}
    if file:find("/libunwind/", 1, true) then
      for _, flag in ipairs(unwind) do job_flags[#job_flags + 1] = flag end
      if file:match("%.cpp$") then
        job_flags[#job_flags + 1] = "-fno-exceptions"
        job_flags[#job_flags + 1] = "-fno-rtti"
        job_flags[#job_flags + 1] = "-std=c++17"
      elseif file:match("%.c$") then
        job_flags[#job_flags + 1] = "-std=c99"
        job_flags[#job_flags + 1] = "-fexceptions"
      end
    else
      for _, flag in ipairs(common) do job_flags[#job_flags + 1] = flag end
      if info.os == "windows" then job_flags[#job_flags + 1] = "-D_LIBCPP_DISABLE_VISIBILITY_ANNOTATIONS" end
      if file:find("/libcxxabi/", 1, true) then
        for _, flag in ipairs(abi) do job_flags[#job_flags + 1] = flag end
        -- (the demangler and the exception code include libc++'s private headers, and libunwind's)
        job_flags[#job_flags + 1] = "-I" .. source .. "/libcxxabi/src"
        if info.os == "windows" then job_flags[#job_flags + 1] = "-D_LIBCXXABI_USE_LLVM_UNWINDER" end
      end
    end
    jobs_list[#jobs_list + 1] = { file, object, job_flags }
    objects[#objects + 1] = object
  end
  print(("sysroot: libc++ and libc++abi for %s (%d files)"):format(triple, #jobs_list))
  helpers.compile(luna, triple, jobs_list, jobs)
  helpers.archive(luna, where.lib .. "/libc++.a", objects)
end

return libcxx

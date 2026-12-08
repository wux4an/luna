-- libc++ and libc++abi for the macOS bundles (internals/specs/release-pipeline.md, phase 5b): compiled by luna from the
-- pinned LLVM sources the way Zig builds them for its targets, because the backend and the programs luna builds for macOS
-- are C++. What goes into the bundle:
--
--   usr/include/c++/v1/   libc++'s headers, its generated `__config_site` and `__assertion_handler`, libc++abi's `cxxabi.h`
--   usr/include/          libunwind's headers (`unwind.h`: the unwinder itself is libSystem's, as on every macOS)
--   usr/lib/libc++.a      libc++ and libc++abi in one archive (the driver links only `-lc++`, as on the Linux bundles)
local fs = require("@std.fs")
local backend = require("scripts.lib.backend")

local libcxx = {}

---The generated header of libc++'s build options (what `__config_site.in` becomes with the choices luna makes: threads,
---the filesystem and locales on, the pthread API, no vendor availability annotations, the serial parallel algorithms).
local CONFIG_SITE = [[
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
#define _LIBCPP_HAS_THREAD_API_PTHREAD 1
#define _LIBCPP_HAS_THREAD_API_EXTERNAL 0
#define _LIBCPP_HAS_THREAD_API_WIN32 0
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

#endif // _LIBCPP___CONFIG_SITE
]]

---The sources of libc++ (the top-level files of libcxx/src, its filesystem and ryu directories; `new.cpp` and
---`int128_builtins.cpp` stay out: libc++abi defines the allocation functions and compiler-rt the 128-bit builtins) and of
---libc++abi (with exceptions; Itanium unwinding through libSystem's unwinder).
local function sources(source)
  local list = {}
  for _, pattern in ipairs({ "libcxx/src/*.cpp", "libcxx/src/filesystem/*.cpp", "libcxx/src/ryu/*.cpp",
    "libcxxabi/src/*.cpp" }) do
    local found = assert(fs.glob(source .. "/" .. pattern))
    table.sort(found)
    for _, file in ipairs(found) do
      local name = file:match("[^/]+$")
      if name ~= "new.cpp" and name ~= "int128_builtins.cpp" and name ~= "cxa_noexception.cpp" then
        list[#list + 1] = file
      end
    end
  end
  return list
end

---Installs libc++'s headers, and libunwind's, into the bundle.
local function install_headers(source, bundle)
  local dest = bundle .. "/usr/include/c++/v1"
  assert(fs.remove(dest, { recursive = true }))
  assert(fs.mkdir(dest:match("^(.*)/[^/]*$"), { parents = true }))
  assert(fs.copy(source .. "/libcxx/include", dest, { recursive = true }))
  -- (the build's own files are not headers)
  for _, name in ipairs({ "CMakeLists.txt", "module.modulemap.in", "libcxx.imp", "__config_site.in" }) do
    fs.remove(dest .. "/" .. name)
  end
  assert(fs.copy(source .. "/libcxx/vendor/llvm/default_assertion_handler.in", dest .. "/__assertion_handler",
    { overwrite = true }))
  assert(fs.write(dest .. "/__config_site", CONFIG_SITE))
  for _, name in ipairs({ "cxxabi.h", "__cxxabi_config.h" }) do
    assert(fs.copy(source .. "/libcxxabi/include/" .. name, dest .. "/" .. name, { overwrite = true }))
  end
  for _, name in ipairs({ "unwind.h", "__libunwind_config.h", "libunwind.h", "unwind_arm_ehabi.h", "unwind_itanium.h" }) do
    assert(fs.copy(source .. "/libunwind/include/" .. name, bundle .. "/usr/include/" .. name, { overwrite = true }))
  end
end

---Builds libc++ for `triple` into `bundle`, with the compiler `luna`.
---@param luna string
---@param triple string
---@param bundle string
---@param work string a scratch directory
---@param jobs integer
---@param helpers {compile: function, archive: function} sysroot.lua's own (jobs of `{source, object, flags}`)
function libcxx.build(luna, triple, bundle, work, jobs, helpers)
  local source = backend.sources(backend.lock(), true)
  install_headers(source, bundle)
  local common = { "-std=c++23", "-nostdinc++", "-isystem", bundle .. "/usr/include/c++/v1",
    "-I" .. source .. "/libcxx/src", "-I" .. source .. "/libc", "-DNDEBUG",
    "-D_LIBCPP_BUILDING_LIBRARY", "-DLIBCXX_BUILDING_LIBCXXABI", "-D_LIBCPP_DISABLE_NEW_DELETE_DEFINITIONS",
    "-fvisibility=hidden", "-fvisibility-inlines-hidden", "-faligned-allocation", "-funwind-tables",
    "-ffile-prefix-map=" .. assert(fs.absolute(".")) .. "=.", "-fdebug-compilation-dir=." }
  local abi = { "-D_LIBCXXABI_BUILDING_LIBRARY", "-D_LIBCXXABI_DISABLE_VISIBILITY_ANNOTATIONS" }
  local jobs_list, objects = {}, {}
  for _, file in ipairs(sources(source)) do
    local object = work .. "/libcxx/" .. file:sub(#source + 2):gsub("/", "_") .. ".o"
    local job_flags = {}
    for _, flag in ipairs(common) do job_flags[#job_flags + 1] = flag end
    if file:find("/libcxxabi/", 1, true) then
      for _, flag in ipairs(abi) do job_flags[#job_flags + 1] = flag end
      -- (the demangler and the exception code include libc++'s private headers, and libunwind's)
      job_flags[#job_flags + 1] = "-I" .. source .. "/libcxxabi/src"
    end
    jobs_list[#jobs_list + 1] = { file, object, job_flags }
    objects[#objects + 1] = object
  end
  print(("sysroot: libc++ and libc++abi for %s (%d files)"):format(triple, #jobs_list))
  helpers.compile(luna, triple, jobs_list, jobs)
  helpers.archive(luna, bundle .. "/usr/lib/libc++.a", objects)
end

return libcxx

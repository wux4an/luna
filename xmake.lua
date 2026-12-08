--[[
 ____________________________
< Luna Build Configuration  >
 ----------------------------
       \   ,__,
        \  (oo)____
           (__)    )\
              ||--|| *
--]]

-- Host dependency: xmake. gen 0, the compiler luna is built with, is the seed (the
-- release pinned in scripts/seed.lock, downloaded and checked by sha256) plus the
-- backend `luna task backend` makes from Alpine's packages and LLVM's sources; the
-- full luna is compiled by Luna's own compiler. docker is the other way to make
-- gen 0, from nothing (the scripts/gen0 container): `xmake f --gen0=docker`. See
-- internals/compiler.md.
--
--   xmake                  builds ./luna
--   xmake f --gen0=docker  gen 0 in the container (default: seed), the check of the seed
--   xmake bundle <arch>    installs the <arch>-linux-musl target in the container (the seed carries them)
--   xmake smoke            runs the tests the working tree's changes reach (`xmake smoke all`: every test)
--   xmake tour             builds luna's documentation (lib/luna/docs), which `xmake` leaves out
--   xmake bootstrap        self-hosting: gen 1 -> gen 2 -> gen 3, checks gen 2 == gen 3
--   LUNA_JOBS=N xmake      parallelism inside the container (default 2)

-- NOTE: Rules
add_rules("mode.debug", "mode.release")

-- Where gen 0 comes from (scripts/xmake/gen0.lua): the seed, or docker from nothing.
option("gen0")
set_default("seed")
set_values("seed", "docker")
set_showmenu(true)
set_description("Where gen 0 comes from: seed (scripts/seed.lock and luna task backend) or docker (from nothing)")
option_end()

-- gnu11 and not c11: Lua with LUA_USE_POSIX uses _longjmp, which musl only
-- declares outside strict mode.
set_languages("gnu11", "cxx17")

-- The same file describes two sides: inside the gen 0 container
-- (LUNA_LLVM_ROOT set) and on the host.
local in_gen0 = os.getenv("LUNA_LLVM_ROOT") ~= nil
-- Inside gen 0: the LLVM clone whose Clang and LLVM tool sources are
-- compiled unchanged into the backend (scripts/gen0/build.sh).
local llvm_src = os.getenv("LUNA_LLVM_SRC") or ""

-- What any generation needs to link a luna without recompiling C++: the
-- backend (ld -r) and its runtime (internals/compiler.md, "Generations").
local host_bundle = "lib/luna/host/x86_64-unknown-linux-musl"

if in_gen0 then
  -- NOTE: Gen 0 (Alpine container)

  --- Options of the LLVM tools: .td -> .inc with the image's llvm-tblgen ---
  -- Each tool generates into build/gen0/tblgen/<tool>/ (several of them
  -- produce an "Opts.inc") and its .cpp files compile with that directory.
  -- before_buildcmd_file runs before the target's .cpp files are compiled.
  rule("llvm.tablegen")
  set_extensions(".td")
  before_buildcmd_file(function(target, batchcmds, sourcefile, opt)
    local llvm = os.getenv("LUNA_LLVM_ROOT")
    local tooldir = path.directory(sourcefile)
    local outputdir = path.join(os.projectdir(), "build/gen0/tblgen", path.filename(tooldir))
    local output = path.join(outputdir, path.basename(sourcefile) .. ".inc")
    batchcmds:show_progress(opt.progress, "${color.build.object}tablegen %s", sourcefile)
    batchcmds:mkdir(outputdir)
    batchcmds:vrunv(path.join(llvm, "bin/llvm-tblgen"), { "-gen-opt-parser-defs",
      "-I", path.join(llvm, "include"), "-I", tooldir, sourcefile, "-o", output })
    -- The .td files include each other (CommonOpts.td): any of them invalidates.
    batchcmds:add_depfiles(os.files(path.join(tooldir, "*.td")))
    batchcmds:set_depmtime(os.mtime(output))
    batchcmds:set_depcache(target:dependfile(output))
  end)
  rule_end()

  --- Backend: the only C++ in the project, compiled only here ---
  target("luna_backend_objs")
  set_kind("static")
  set_default(false)
  set_targetdir("build/gen0")
  add_rules("llvm.tablegen")
  add_files("src/backend/*.cpp")
  add_files(path.join(llvm_src, "clang/tools/driver/cc1_main.cpp"),
    path.join(llvm_src, "clang/tools/driver/cc1as_main.cpp"))
  -- LLVM tools, unchanged, from the LLVM clone. The .td files that
  -- are only included from others produce no .inc of their own.
  add_files(path.join(llvm_src, "llvm/tools/llvm-ar/*.cpp"))
  add_files(path.join(llvm_src, "llvm/tools/llvm-objcopy/*.td|CommonOpts.td"))
  add_files(path.join(llvm_src, "llvm/tools/llvm-objcopy/*.cpp"), { includedirs = "build/gen0/tblgen/llvm-objcopy" })
  add_files(path.join(llvm_src, "llvm/tools/llvm-nm/*.td"))
  add_files(path.join(llvm_src, "llvm/tools/llvm-nm/*.cpp"), { includedirs = "build/gen0/tblgen/llvm-nm" })
  add_files(path.join(llvm_src, "llvm/tools/llvm-readobj/*.td"))
  add_files(path.join(llvm_src, "llvm/tools/llvm-readobj/*.cpp"), { includedirs = "build/gen0/tblgen/llvm-readobj" })
  add_includedirs("src/backend")
  add_sysincludedirs("vendor/backend/include")

  --- Host bundle: backend + only the LLVM/Clang/LLD members it uses ---
  -- A single relocatable object (ld -r): the full libs weigh ~2.5 GB and
  -- there is no need to take them out of the image.
  target("luna_backend")
  set_kind("phony")
  set_default(false)
  add_deps("luna_backend_objs")
  on_build(function(target)
    local objs = target:dep("luna_backend_objs"):targetfile()
    local host = path.join(os.projectdir(), host_bundle)
    local out = path.join(host, "libluna_backend.a")
    if os.isfile(out) and os.mtime(out) >= os.mtime(objs) then
      return
    end

    local llvm = os.getenv("LUNA_LLVM_ROOT")
    local libs = {}
    for _, pattern in ipairs({ path.join(os.projectdir(), "vendor/backend/lib/liblld*.a"),
      path.join(llvm, "lib/libclang*.a"),
      path.join(llvm, "lib/libLLVM*.a") }) do
      -- Sorted: os.files lists in the filesystem's order, and `ld -r` pulls a different set of members
      -- (libclangIncludeFixer's, with symbols that are not linked) when the archives come in another order.
      local found = os.files(pattern)
      table.sort(found)
      for _, lib in ipairs(found) do
        -- libclang.a is libclang's C API (CIndex); we do not use it.
        if path.filename(lib) ~= "libclang.a" then
          table.insert(libs, lib)
        end
      end
    end
    assert(#libs > 2, "the static LLVM/Clang/LLD libs were not found")

    -- --start-group/--end-group: the libs have circular dependencies.
    local relocatable = path.join(os.projectdir(), "build/gen0/luna_backend.o")
    local args = { "-r", "-o", relocatable, "--whole-archive", objs, "--no-whole-archive", "--start-group" }
    table.join2(args, libs)
    table.insert(args, "--end-group")
    os.vrunv("ld", args)

    os.mkdir(host)
    os.tryrm(out)
    os.vrunv("ar", { "rcs", out, relocatable })
    os.rm(relocatable)
    -- C++ runtime of the backend (Alpine's libstdc++, same musl as the
    -- target bundle) and dependencies of libLLVMSupport.
    for _, lib in ipairs({ "libstdc++.a", "libzstd.a", "libz.a" }) do
      os.cp(path.join("/usr/lib", lib), host)
    end
  end)

  --- gen 0 compiler: backend without the Lua runtime ---
  target("luna_gen0")
  set_kind("binary")
  set_default(false)
  set_basename("luna")
  set_targetdir("build/gen0")
  add_files("src/backend/gen0_main.c")
  add_includedirs("src/backend")
  add_deps("luna_backend")

  -- Data luna looks for next to its install: the default target bundle
  -- and Clang's internal headers (the compiler's, not the target's).
  before_build(function(target)
    os.vexec("sh scripts/target.sh x86_64")
    local headers = path.join(os.projectdir(), "lib/clang/22/include")
    if not os.isdir(headers) then
      os.cp(path.join(os.getenv("LUNA_LLVM_ROOT"), "lib/clang/22/include"), headers)
    end
  end)

  -- Names under which xmake recognizes it as a regular clang.
  after_build(function(target)
    for _, name in ipairs({ "clang", "clang++" }) do
      os.vrunv("ln", { "-sf", "luna", path.join(target:targetdir(), name) })
    end
  end)

  add_linkdirs(host_bundle)
  add_links("luna_backend", "stdc++", "zstd", "z")
  add_ldflags("-static", { force = true })
else
  add_rules("plugin.compile_commands.autoupdate", { outputdir = "." })

  -- NOTE: Toolchain
  --- luna: the gen 0 compiler (build/gen0/clang, clang++) ---
  toolchain("luna")
  set_kind("standalone")
  set_description("Luna compiler (embedded Clang/LLD, see internals/compiler.md)")
  on_check(function(toolchain)
    import("gen0", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
    return gen0.compiler() ~= nil
  end)
  on_load(function(toolchain)
    local gen0 = path.join(os.projectdir(), "build/gen0")
    toolchain:set("toolset", "cc", path.join(gen0, "clang"))
    toolchain:set("toolset", "cxx", path.join(gen0, "clang++"))
    toolchain:set("toolset", "as", path.join(gen0, "clang"))
    toolchain:set("toolset", "ld", path.join(gen0, "clang++"))
  end)
  toolchain_end()

  -- NOTE: Main targets

  --- Gen 0: backend and bootstrap compiler, inside the container ---
  target("gen0")
  set_kind("phony")
  -- luna is compiled with what this target produces: nothing that depends
  -- on it starts compiling until it finishes.
  set_policy("build.fence", true)
  on_build(function(target)
    import("gen0", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
    gen0.build()
  end)

  --- Third-party C sources ---
  -- Fetched from scripts/deps.lock before any target that compiles them
  -- loads (scripts/xmake/deps.lua).
  target("deps")
  set_kind("phony")
  on_load(function()
    import("deps", { rootdir = path.join(os.projectdir(), "scripts/xmake") }).prepare()
  end)

  --- Main binary ---
  target("luna")
  set_kind("binary")
  set_targetdir(".")
  set_toolchains("luna")
  add_deps("gen0", "deps")

  -- xmake does not notice changes in the compiler (same path) nor in the
  -- libs linked with -l: if gen 0 is newer than luna, everything is
  -- recompiled and linked again.
  before_build(function(target)
    -- @std.datetime's zones, compiled by zic built with gen 0.
    import("tzdata", { rootdir = path.join(os.projectdir(), "scripts/xmake") }).update()
    -- What the build knows about itself: version, commit, targets (written only when it changes).
    import("luna_build", { rootdir = path.join(os.projectdir(), "scripts/xmake") }).update(host_bundle)

    local gen0 = path.join(os.projectdir(), "build/gen0/luna")
    local out = target:targetfile()
    if os.isfile(out) and os.mtime(gen0) > os.mtime(out) then
      os.vrunv("rm", { "-rf", target:objectdir(), out })
    end

    -- Sources `luna build` compiles per target, as an exact mirror (only
    -- what changed is rewritten; whatever is left over is deleted):
    --   lib/luna/runtime/  Lua 5.1.5 (without the lua/luac programs) and
    --                      the common entry
    --   lib/luna/std/      native @std modules (their .c/.h, build.conf + deps/)
    --                      and std.h, which declares their luaopen_std_*
    local root = os.projectdir()
    local function mirror(files, dest)
      for relative, file in pairs(files) do
        local copy = path.join(dest, relative)
        if not os.isfile(copy) or io.readfile(copy) ~= io.readfile(file) then
          os.mkdir(path.directory(copy))
          os.cp(file, copy)
        end
      end
      for _, copy in ipairs(os.files(path.join(dest, "**"))) do
        if not files[path.relative(copy, dest)] then
          os.rm(copy)
        end
      end
    end

    local runtime = {}
    for _, pattern in ipairs({ "deps/lua-5.1.5/src/*.c", "deps/lua-5.1.5/src/*.h",
      "src/runtime/*.c", "src/runtime/*.h" }) do
      for _, file in ipairs(os.files(path.join(root, pattern))) do
        local name = path.filename(file)
        if name ~= "lua.c" and name ~= "luac.c" and name ~= "print.c" then
          runtime[name] = file
        end
      end
    end
    mirror(runtime, path.join(root, "lib/luna/runtime"))

    -- Headers shared by every module (std.h, errors.h) at the top.
    local std = {}
    for _, header in ipairs(os.files(path.join(root, "src/std/*.h"))) do
      std[path.filename(header)] = header
    end
    for _, native in ipairs(os.files(path.join(root, "src/std/*/native.c"))) do
      local dir = path.directory(native)
      local name = path.filename(dir)
      -- Two plain globs: xmake 3.1 does not read a character class (`*.[ch]`) as 3.0 does.
      for _, file in ipairs(table.join(os.files(path.join(dir, "*.c")), os.files(path.join(dir, "*.h")),
        os.files(path.join(dir, "build.conf")))) do
        std[path.join(name, path.filename(file))] = file
      end
      for _, file in ipairs(os.files(path.join(dir, "deps/**"))) do
        std[path.join(name, path.relative(file, dir))] = file
      end
      -- (headers a module's build.conf puts on the include path: src/std/http/compat)
      for _, file in ipairs(os.files(path.join(dir, "compat/**"))) do
        std[path.join(name, path.relative(file, dir))] = file
      end
    end
    mirror(std, path.join(root, "lib/luna/std"))

    -- luna doc's site (internals/specs/luna-doc.md): its pages, CSS and script
    -- (src/cmd/doc/site/) and its fonts (scripts/deps.lock's font_*).
    local doc = {}
    for _, file in ipairs(os.files(path.join(root, "src/cmd/doc/site/**"))) do
      doc[path.relative(file, path.join(root, "src/cmd/doc/site"))] = file
    end
    for _, file in ipairs(os.files(path.join(root, "deps/fonts/*/*"))) do
      doc[path.join("fonts", path.filename(file))] = file
    end
    mirror(doc, path.join(root, "lib/luna/doc"))
  end)

  -- main.c includes build/gen/luna_build.h (scripts/xmake/luna_build.lua, internals/specs/build-info.md)
  add_files("src/cmd/main.c", { includedirs = "build/gen" })
  add_files("src/cmd/run/run.c", "src/std/*.c",
    "src/runtime/*.c", "src/core/compiler.c", "src/core/sha256.c")
  add_includedirs("src", "src/backend")

  -- Embedded Lua sources (src/core/embedded.h): the command line
  -- (every src/cmd/**.lua -> luna.cmd.<path>; <dir>/<dir>.lua is the
  -- directory's module: src/cmd/build/build.lua -> luna.cmd.build, and
  -- src/cmd/cmd.lua -> luna.cmd), luna's translations (src/i18n/<lang>.lua
  -- -> luna.i18n.<lang>) and the Lua of the @std modules: src/std/<name>/<name>.lua of a Lua module (no native.c)
  -- or of a mixed one (native.c too). In a native module it is a `---@meta`
  -- annotation stub and is not embedded (internals/specs/std-conventions.md).
  on_load(function(target)
    -- The C of each @std module: its own files and the third-party
    -- code in src/std/<name>/deps/<lib>/ (fetched from
    -- scripts/deps.lock), as `luna build` compiles them
    -- (src/cmd/build/runtime.lua): scripts/xmake/std_build.lua, with the
    -- module's build.conf if it has one. The dependencies are
    -- prepared first: the `deps` target's on_load may not have run yet.
    import("deps", { rootdir = path.join(os.projectdir(), "scripts/xmake") }).prepare()
    local std_build = import("std_build", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
    for _, dir in ipairs(os.dirs(path.join(os.projectdir(), "src/std/*"))) do
      std_build.add(target, dir)
    end

    import("embed_lua", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
    local root = os.projectdir()
    local modules = {}
    local cmd = path.join(root, "src/cmd")
    for _, file in ipairs(os.files(path.join(cmd, "**.lua"))) do
      local parts = path.relative(file, cmd):gsub("%.lua$", ""):split("/", { plain = true })
      if #parts >= 2 and parts[#parts] == parts[#parts - 1] then
        table.remove(parts)
      end
      local name = "luna.cmd"
      if not (#parts == 1 and parts[1] == "cmd") then
        name = name .. "." .. table.concat(parts, ".")
      end
      table.insert(modules, { name = name, file = file, chunkname = "@" .. path.relative(file, root) })
    end
    -- luna's translations (internals/specs/std-i18n.md): src/i18n/<lang>.lua
    -- is luna.i18n.<lang>.
    for _, file in ipairs(os.files(path.join(root, "src/i18n/*.lua"))) do
      table.insert(modules, {
        name = "luna.i18n." .. path.basename(file),
        file = file,
        chunkname = "@" .. path.relative(file, root),
      })
    end
    for _, dir in ipairs(os.dirs(path.join(root, "src/std/*"))) do
      local name = path.filename(dir)
      local file = path.join(dir, name .. ".lua")
      local stub = os.isfile(path.join(dir, "native.c"))
        and io.readfile(file):match("^%-%-%-@meta\n") ~= nil
      if os.isfile(file) and not stub then
        table.insert(modules, {
          name = "@std." .. name,
          file = file,
          chunkname = "@std/" .. name .. ".lua",
        })
      end
      -- Its submodules: src/std/<name>/<sub>.lua is @std.<name>.<sub>
      -- (@std.compress.gzip), unless it is a `---@meta` stub.
      for _, sub in ipairs(os.files(path.join(dir, "*.lua"))) do
        local subname = path.basename(sub)
        if subname ~= name and not io.readfile(sub):match("^%-%-%-@meta\n") then
          table.insert(modules, {
            name = "@std." .. name .. "." .. subname,
            file = sub,
            chunkname = "@std/" .. name .. "/" .. subname .. ".lua",
          })
        end
      end
      -- Its internal submodules: src/std/<name>/internal/<sub>.lua is
      -- @std.<name>.internal.<sub>, for @std code only (as cores).
      for _, sub in ipairs(os.files(path.join(dir, "internal/*.lua"))) do
        local subname = path.basename(sub)
        table.insert(modules, {
          name = "@std." .. name .. ".internal." .. subname,
          file = sub,
          chunkname = "@std/" .. name .. "/internal/" .. subname .. ".lua",
        })
      end
    end
    local output = path.join(root, "build/gen/embedded_lua.c")
    os.mkdir(path.directory(output))
    target:add("files", embed_lua.generate(modules, output))
  end)

  -- Fetched into deps/ (scripts/deps.lock): luna itself compiles them, so
  -- no glibc objects from the system get mixed into a static musl binary.
  add_files("deps/argparse-1.1.0/argparse.c")
  add_files("deps/lua-5.1.5/src/*.c|lua.c|luac.c|print.c",
    { cflags = "-Wno-parentheses-equality" })
  add_includedirs("deps/argparse-1.1.0", "deps/lua-5.1.5/src")
  add_defines("LUA_USE_POSIX")

  -- libstdc++.a (xmake passes it as -l:libstdc++.a) and not stdc++: Clang's
  -- driver rewrites -lstdc++ to the configured stdlib
  -- (libc++ in luna.cfg). No zstd or z: LLVM uses @std.compress's
  -- (the same versions, src/std/compress/deps/), one copy in luna.
  add_linkdirs(host_bundle)
  add_links("luna_backend", "libstdc++.a", "unwind")
end

-- LuaLS, luna's companion for lint, fmt, lsp and doc (internals/specs/luals.md):
-- compiled by the luna just built, for the host, from deps/luals-<version>/
-- (scripts/xmake/luals.lua). Another target: `xmake luals <arch>`.
if not in_gen0 then
  target("luals")
  set_kind("phony")
  add_deps("luna")
  on_build(function(target)
    import("luals", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
    -- The host's triple: the host bundle's (lib/luna/host/<triple>).
    local host = path.filename(os.dirs(path.join(os.projectdir(), "lib/luna/host/*"))[1])
    luals.install(luals.build(host, path.join(os.projectdir(), "luna")))
  end)
end

-- luna's documentation for `luna --tour` (internals/specs/luna-doc.md, decision 46):
-- lib/luna/docs/, built by the luna just built once LuaLS is installed
-- (scripts/xmake/tour.lua: a stamp of its inputs skips it when nothing changed).
-- Not part of the default build (a few minutes after any change to an @std file):
-- `xmake tour`, `luna task tour` and `luna task all` build it, and so does the checkpoint.
if not in_gen0 then
  target("tour")
  set_kind("phony")
  set_default(false)
  add_deps("luals")
  on_build(function(target)
    import("tour", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
    tour.build(path.join(os.projectdir(), "luna"))
  end)
end

-- NOTE: Tasks

task("bundle")
set_category("plugin")
on_run(function()
  import("core.base.option")
  import("gen0", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
  gen0.run({ "sh", "scripts/target.sh", option.get("arch") })
end)
set_menu({
  usage = "xmake bundle [arch]",
  description = "Installs a target bundle <arch>-linux-musl from Alpine's packages.",
  options = { { nil, "arch", "v", "x86_64", "Architecture (x86_64, aarch64, riscv64, ...)." } },
})

-- LuaLS for another target (internals/specs/luals.md): build/luals/<triple>/,
-- compiled by ./luna with that target's bundle (`xmake bundle <arch>` first).
task("luals")
set_category("plugin")
on_run(function()
  import("core.base.option")
  import("luals", { rootdir = path.join(os.projectdir(), "scripts/xmake") })
  local arch = option.get("arch")
  if arch ~= "x86_64" and arch ~= "aarch64" and arch ~= "riscv64" then
    raise("xmake luals: unsupported architecture %s (x86_64, aarch64, riscv64)", tostring(arch))
  end
  print(luals.build(arch .. "-unknown-linux-musl", path.join(os.projectdir(), "luna")))
end)
set_menu({
  usage = "xmake luals [arch]",
  description = "Compiles LuaLS for <arch>-linux-musl into build/luals/<triple>/.",
  options = { { nil, "arch", "v", "aarch64", "Architecture (x86_64, aarch64, riscv64)." } },
})

-- The tests: tests/run.lua, the ones the working tree's changes reach unless a selection is given
-- (`xmake smoke std:yaml build`, `xmake smoke quick`; see tests/README.md).
task("smoke")
set_category("plugin")
on_run(function()
  import("core.base.option")
  os.cd(os.projectdir())
  local selection = option.get("selection")
  os.execv(path.join(os.projectdir(), "luna"),
    table.join({ "run", "tests/run.lua" }, selection and #selection > 0 and selection or {}))
end)
set_menu({
  usage = "xmake smoke [selection...]",
  description = "Runs the tests (tests/run.lua): those the changes reach, or the suites, suite:items or profile given.",
  options = {
    { nil, "selection", "vs", nil, "Suites (compiler tools run test watch build project std cross),",
      "suite:items (std:yaml,html) or a profile (quick, all); --why and --changed too." } },
})

-- Self-hosting: gen N compiles the full luna with its embedded Clang and
-- links it with the host bundle -> gen N+1. The files and flags come from
-- the luna target above. It uses neither docker nor anything from the system.
task("bootstrap")
set_category("plugin")
on_run(function()
  import("core.project.config")
  import("core.project.project")
  local root = os.projectdir()
  os.cd(root)
  assert(os.isfile("luna"), "./luna (gen 1) is missing: run `xmake` first")
  config.load()
  local luna = project.target("luna")

  local flags = { "-O2" }
  for _, define in ipairs(table.wrap(luna:get("defines"))) do
    table.insert(flags, "-D" .. define)
  end
  for _, dir in ipairs(table.wrap(luna:get("includedirs"))) do
    table.insert(flags, "-I" .. path.absolute(dir, root))
  end
  -- Sources grouped by directory, each group with the include paths,
  -- defines and flags its files have in the luna target (a module's
  -- deps/<lib>/, its build.conf): one
  -- `cc -c` per group, in its own object directory (several modules
  -- have a native.c), then one link.
  local groups, by_dir, count = {}, {}, 0
  for _, file in ipairs(luna:sourcefiles()) do
    local dir = path.directory(path.absolute(file, root))
    if not by_dir[dir] then
      local config = luna:fileconfig(file) or {}
      local includes = {}
      for _, include in ipairs(table.wrap(config.includedirs)) do
        table.insert(includes, "-I" .. path.absolute(include, root))
      end
      for _, define in ipairs(table.wrap(config.defines)) do
        table.insert(includes, "-D" .. define)
      end
      for _, flag in ipairs(table.wrap(config.cflags)) do
        table.insert(includes, flag)
      end
      by_dir[dir] = { includes = includes, sources = {} }
      table.insert(groups, by_dir[dir])
    end
    table.insert(by_dir[dir].sources, path.absolute(file, root))
    count = count + 1
  end
  local libs = {}
  for _, dir in ipairs(table.wrap(luna:get("linkdirs"))) do
    table.insert(libs, "-L" .. dir)
  end
  for _, link in ipairs(table.wrap(luna:get("links"))) do
    -- Same as xmake: a name with an extension goes as -l:<file>.
    table.insert(libs, (link:endswith(".a") and "-l:" or "-l") .. link)
  end

  local function build(compiler, gen)
    -- luna finds the project's lib/ by walking up from its directory.
    -- rm -rf and not os.tryrm: os.tryrm follows symlinks to directories and
    -- deletes their real contents.
    local dir = path.join("build/bootstrap", "gen" .. gen)
    os.vrunv("rm", { "-rf", dir })
    os.mkdir(dir)
    local out = path.join(dir, "luna")
    print("gen %d: %s cc (%d files) -> %s", gen, compiler, count, out)
    local objects = {}
    for i, group in ipairs(groups) do
      local objdir = path.absolute(path.join(dir, "objs", tostring(i)), root)
      os.mkdir(objdir)
      local args = { "-i", compiler, "cc" }
      table.join2(args, flags, group.includes, { "-c" }, group.sources)
      os.execv("env", args, { curdir = objdir })
      for _, source in ipairs(group.sources) do
        table.insert(objects, path.join(objdir, path.basename(source) .. ".o"))
      end
    end
    local args = { "-i", compiler, "cc" }
    table.join2(args, objects, libs, { "-o", out })
    os.execv("env", args)
    return out
  end

  local gen2 = build(path.absolute("luna"), 2)
  local gen3 = build(path.absolute(gen2), 3)
  local h2, h3 = hash.sha256(gen2), hash.sha256(gen3)
  print("gen 2 sha256 %s", h2)
  print("gen 3 sha256 %s", h3)
  if h2 ~= h3 then
    raise("self-hosting NOT reproducible: gen 2 != gen 3")
  end
  print("✅ fixed point: gen 2 == gen 3 byte for byte")
  -- LUNA_BOOTSTRAP_NOTESTS=1 (CI, which runs the quick suites in other jobs): the fixed point only.
  if os.getenv("LUNA_BOOTSTRAP_NOTESTS") then
    return
  end
  -- gen 3 runs the quick profile: every suite but the cross binaries
  -- (the compiler suite already builds and runs cross programs).
  os.execv(path.absolute(gen3), { "run", "tests/run.lua", "quick" }, { envs = { LUNA = path.absolute(gen3) } })
end)
set_menu({
  usage = "xmake bootstrap",
  description = "Self-hosting: gen 1 -> gen 2 -> gen 3 and checks gen 2 == gen 3.",
  options = {},
})

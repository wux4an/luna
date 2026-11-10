-- `luna build` (internals/specs/luna-build.md): the command and its pipeline.
--   options (+ Luna.toml) -> targets -> modules (bytecode) -> @std.embed
--   files -> per target: cached runtime and native @std objects -> link
local cli = require("@std.cli")
local fs = require("@std.fs")
local time = require("@std.time")
local codegen = require("luna.cmd.build.codegen")
local embed = require("luna.cmd.build.embed")
local jobs = require("luna.cmd.build.jobs")
local resolve = require("luna.cmd.build.resolve")
local runtime = require("luna.cmd.build.runtime")
local targets = require("luna.cmd.build.targets")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

-- User errors: message without a traceback and exit code 1. An unexpected
-- error (a bug) exits with a traceback through the runtime.
-- An error with its code (internals/specs/luna-lint.md), exit 1.
local function fail(message, code)
  require("luna.cmd.lib.ui").fail("build", message, code)
end

local function basename(file)
  return file:match("([^/]+)$") or file
end

local function directory(file)
  return file:match("^(.*)/[^/]*$") or "."
end

local function without_dot_slash(file)
  return (file:gsub("^%./", ""))
end

local LDFLAGS = runtime.LDFLAGS

local from_cwd = require("luna.cmd.lib.paths").from_cwd

local function size_text(bytes)
  if bytes < 1024 then
    return ("%d B"):format(bytes)
  elseif bytes < 1024 * 1024 then
    return ("%d KB"):format(math.floor(bytes / 1024 + 0.5))
  end
  return ("%.1f MB"):format(bytes / (1024 * 1024))
end

-- options: {entry?, output?, optimize?, targets = {...}, quiet, verbose, scripts?}
-- (scripts: the results of build.lua already run, by target triple;
-- resolve: options of resolve.program, for luna test's program)
local function build(options)
  local err, code

  -- Project mode: no input file, the nearest Luna.toml upwards.
  local project
  local entry = options.entry
  if not entry then
    local root = config.find(".")
    if not root then
      fail(t("no input file and no Luna.toml in this directory or above: "
        .. "pass a file (luna build app.lua) or create a project (luna init)"), "E0607")
    end
    project, err, code = config.load(root)
    if not project then
      fail(err, code)
    end
    -- [build] entry = false: no Lua program, only the build script.
    entry = project.build.entry and from_cwd(root .. "/" .. project.build.entry) or nil
    if not entry and not require("luna.cmd.build.script").path(project) then
      fail(t("this project has no Lua entry ([build] entry = false) and no build script"), "E1110")
    end
  end
  local mode = options.optimize or (project and project.build.optimize) or "speed"

  -- Locked dependencies (internals/specs/dependencies.md): .luna/deps/ made to match Luna.lock, a
  -- missing tree fetched, before anything is resolved.
  do
    local deps_root = project and project.root
    if not deps_root and entry then
      local absolute = fs.realpath(directory(entry))
      deps_root = absolute and internal.find_root(absolute)
    end
    if deps_root then
      local ok, deps_err, deps_code = require("luna.cmd.deps.project").ensure(deps_root,
        { offline = options.offline })
      if not ok then fail(deps_err, deps_code) end
    end
  end

  local specs = options.targets
  if #specs == 0 and project then
    specs = project.build.targets
  end
  local chosen, seen = {}, {}
  for _, spec in ipairs(#specs > 0 and specs or { false }) do
    local target
    target, err, code = targets.resolve(spec or nil, internal.host_triple())
    if not target then
      fail(err, code)
    end
    if not seen[target.triple] then
      seen[target.triple] = true
      chosen[#chosen + 1] = target
    end
  end
  local no_entry = project and not entry
  if options.output and #chosen > 1 and not no_entry then
    fail(t("-o needs a single target ({n} given): with several, each binary is <name>-<os>-<arch>", { n = #chosen }),
      "E0408")
  end

  -- One binary per target: <name> with one target, <name>-<os>-<arch> with more.
  local base
  if no_entry then
    base = ""
  elseif project then
    base = from_cwd(project.root .. "/" .. project.build.output .. "/" .. project.package.name)
  else
    base = (basename(entry):gsub("%.lua$", ""))
  end
  for _, target in ipairs(chosen) do
    target.output = options.output or (#chosen == 1 and base or base .. "-" .. targets.label(target))
    if not no_entry and without_dot_slash(target.output) == without_dot_slash(entry) then
      fail(t("the output would overwrite the input ({path}); choose another one with -o", { path = target.output }),
        "E0407")
    end
  end

  -- The binary goes to [build] output like what build.install copies: never
  -- through a link (a repository may commit `dist` pointing at $HOME). A
  -- file given with -o is the user's choice.
  if project and not no_entry and not options.output then
    local link = require("luna.cmd.lib.paths").link_in(project.root, project.build.output)
    if link then
      fail(t("the binary is not written through a link: {path} is one (or not a directory)",
        { path = from_cwd(link) }), "E1112")
    end
  end

  -- build.lua (internals/specs/build-script.md): once for each target, before
  -- anything is resolved or compiled. Project mode only.
  for _, target in ipairs(chosen) do
    target.script = options.scripts and options.scripts[target.triple]
    if project and not target.script then
      target.script = require("luna.cmd.build.script").run(project,
        { target = target, mode = mode, flags = options.permissions })
    end
  end

  -- What the script installed goes to the output directory: `-o` (a directory
  -- without an entry, else the directory of the binary) or [build] output;
  -- with several targets, in a directory of each.
  if project then
    for _, target in ipairs(chosen) do
      local installs = target.script and target.script.installs or {}
      local base_dir
      if no_entry then
        base_dir = options.output or from_cwd(project.root .. "/" .. project.build.output)
      else
        base_dir = options.output and directory(options.output) or from_cwd(project.root .. "/" .. project.build.output)
      end
      local below = options.output and "" or project.build.output
      if #chosen > 1 and no_entry then
        base_dir = base_dir .. "/" .. targets.label(target)
        below = below .. "/" .. targets.label(target)
      end
      for _, install in ipairs(installs) do
        local destination = base_dir .. "/" .. install.dest
        -- Never through a link: what a project commits as `dist` (or as a
        -- directory in it) must not lead a build out of the project. A
        -- directory the user gave with -o is theirs, and what is under it is not.
        local link = require("luna.cmd.lib.paths").link_in(options.output and base_dir or project.root,
          (options.output and "" or below .. "/") .. directory(install.dest))
        if link then
          fail(t("build.install does not write through a link: {path} is one (or not a directory)",
            { path = from_cwd(link) }), "E1112")
        end
        if not require("luna.cmd.build.installs").same(install.source, destination) then
          local made, make_err = fs.mkdir(directory(destination), { parents = true })
          -- The copy is made in a file luna creates (a name nobody can guess,
          -- made only if it is new, so a link there is never written through)
          -- and takes the place of the destination, a link or not.
          local temporary
          if made then
            temporary, make_err = fs.temp_file({ dir = directory(destination) .. "/", prefix = ".luna-install-" })
            made = temporary ~= nil
          end
          if made then made, make_err = fs.copy(install.source, temporary, { overwrite = true, preserve = true }) end
          if made then made, make_err = fs.rename(temporary, destination) end
          if not made then
            if temporary then fs.remove(temporary) end
            fail(make_err, "E0001")
          end
        end
      end
      -- What an earlier run installed here and this one does not (only that:
      -- luna removes what luna wrote), unless a link took its place.
      if target.script and target.script.results then
        local files = require("luna.cmd.build.installs")
        local manifest = files.manifest_path(target.script.results, base_dir)
        local now = {}
        for _, install in ipairs(installs) do now[#now + 1] = install.dest end
        for _, dest in ipairs(files.stale(files.load(manifest), now)) do
          local gone = base_dir .. "/" .. dest
          local info = fs.lstat(gone)
          local link = require("luna.cmd.lib.paths").link_in(options.output and base_dir or project.root,
            (options.output and "" or below .. "/") .. directory(dest))
          if info and info.type == "file" and not link then fs.remove(gone) end
        end
        files.save(manifest, now)
      end
      if no_entry and not options.quiet then
        io.stdout:write(t("installed {files} in {dir} ({target}, {mode})", {
          files = t.plural("{n} file", "{n} files", #installs),
          dir = base_dir,
          target = (targets.label(target):gsub("%-", "/", 1)),
          mode = mode,
        }), "\n")
      end
    end
    if no_entry then return end
  end

  -- main.c (data only) in a work directory of this process; the program
  -- (modules, embedded files) is made for each target, after its build script.
  local cache
  cache, err, code = runtime.cache_dir()
  if not cache then
    fail(err, code)
  end
  local work = ("%s/tmp/%d-link"):format(cache, internal.pid())
  local ok, mkdir_err = fs.mkdir(work, { parents = true })
  if not ok then
    fail(mkdir_err, "E0001")
  end
  local function cleanup()
    fs.remove(work, { recursive = true })
  end

  -- -> program, main.c, what the report says about the program
  local first = true
  local function prepare(target)
    local generated = {}
    for _, module in ipairs(target.script and target.script.modules or {}) do
      generated[module.name] = module.file
    end
    local program
    local natives = {}
    for _, native in ipairs(target.script and target.script.natives or {}) do natives[native.name] = native end
    program, err, code = resolve.program(entry, generated, natives, options.resolve)
    if not program then
      cleanup()
      fail(err, code)
    end
    if first then
      for _, warning in ipairs(program.warnings) do
        require("luna.cmd.lib.ui").warn(warning, "W0301")
      end
      -- The linter, before anything is compiled (internals/specs/luna-lint.md).
      local middleware = require("luna.cmd.lint.middleware")
      if options.lint ~= false and middleware.enabled(project) then
        local depth = require("@std.tty").colors(io.stderr)
        local errors = middleware.gate(entry, project or middleware.project(program.root), depth)
        if errors > 0 then
          cleanup()
          fail(t("{count} lint error(s) in the program: fix them, or build with --no-lint", { count = errors }),
            "E0412")
        end
      end
      first = false
    end

    -- Files declared with @std.embed.
    program.embed, err, code = embed.resolve(program, target.script and target.script.files)
    if not program.embed then
      cleanup()
      fail(err, code)
    end
    local main_c = ("%s/main-%s.c"):format(work, target.triple)
    local written, write_err = fs.write(main_c, codegen.main_c(program))
    if not written then
      cleanup()
      fail(write_err, "E0001")
    end

    -- What the report says about the program.
    local lua_modules, std_names = 0, {}
    for _, module in ipairs(program.modules) do
      if module.name:match("^@std%.") then
        std_names[#std_names + 1] = module.name:sub(6)
      else
        lua_modules = lua_modules + 1
      end
    end
    for _, name in ipairs(program.natives) do
      -- The core of a mixed module (or a part of it) is already named by its Lua part.
      if not name:find(".native", 1, true) then
        std_names[#std_names + 1] = name
      end
    end
    table.sort(std_names)
    local details = { ("lua: %s + %s"):format(program.entry.chunkname:sub(2),
      t.plural("{n} module", "{n} modules", lua_modules)) }
    if #std_names > 0 then
      details[#details + 1] = "@std: " .. table.concat(std_names, ", ")
    end
    if #program.build_natives > 0 then
      local names = {}
      for _, native in ipairs(program.build_natives) do names[#names + 1] = native.name end
      details[#details + 1] = "native: " .. table.concat(names, ", ")
    end
    if #program.embed.files > 0 then
      local bytes = 0
      for _, file in ipairs(program.embed.files) do
        bytes = bytes + file.size
      end
      details[#details + 1] = t("embedded: {files}, {size}", {
        files = t.plural("{n} file", "{n} files", #program.embed.files), size = size_text(bytes) })
    end
    return program, main_c, details
  end

  -- One link per target; each output is written to a temporary next to it and
  -- published with rename: a failure never leaves a partial binary.
  for _, target in ipairs(chosen) do
    local started = time.monotonic()
    local program, main_c, details = prepare(target)
    local objects = {}
    local object
    object, err, code = runtime.object(target, mode, { verbose = options.verbose })
    if not object then
      cleanup()
      fail(err, code)
    end
    objects[1] = object
    local linked = {}
    for _, name in ipairs(program.natives) do
      -- "fs.native" is compiled from lib/luna/std/fs/, like "json" from json/;
      -- "crypto.native.tls" is in crypto's object, linked once.
      local module = name:match("^[^.]+")
      if not linked[module] then
        linked[module] = true
        object, err, code = runtime.std_object(module, target, mode, { verbose = options.verbose })
        if not object then
          cleanup()
          fail(err, code)
        end
        objects[#objects + 1] = object
      end
    end

    -- build.lua's native modules, the ones the program requires.
    local cxx = false
    local linked = {}
    for _, native in ipairs(program.build_natives) do
      local objects_of = native.objects
      if native.build then
        local made, build_message, build_code = native.build(target, mode, { verbose = options.verbose })
        if not made then
          cleanup()
          fail(build_message, build_code)
        end
        objects_of = made
      end
      -- An object shared by two native modules is linked once.
      for _, file in ipairs(objects_of) do
        if not linked[file] then
          linked[file] = true
          objects[#objects + 1] = file
        end
      end
      cxx = cxx or native.cxx
    end

    local output = target.output
    ok, mkdir_err = fs.mkdir(directory(output), { parents = true })
    if not ok then
      cleanup()
      fail(mkdir_err, "E0001")
    end
    local temporary = ("%s/.%s.luna-%d"):format(directory(output), basename(output), internal.pid())
    local link = { cxx and "c++" or "cc", "--target=" .. target.triple }
    for _, flag in ipairs(runtime.CFLAGS[mode]) do link[#link + 1] = flag end
    link[#link + 1] = "-I" .. runtime.source_dir()
    link[#link + 1] = "-std=gnu23" -- #embed; only main.c is compiled here
    -- Reproducible debug information: neither the current directory nor
    -- this process's work directory end up in the binary.
    link[#link + 1] = "-fdebug-compilation-dir=."
    link[#link + 1] = "-ffile-prefix-map=" .. work .. "=."
    -- DWARF 5's line table holds an MD5 of main.c, whose #embed lines name the
    -- files of build.lua (in luna's cache): DWARF 4 has none, so debug binaries
    -- stay the same from any directory and cache.
    if mode == "debug" then link[#link + 1] = "-gdwarf-4" end
    link[#link + 1] = main_c
    for _, file in ipairs(objects) do link[#link + 1] = file end
    link[#link + 1] = "-o"
    link[#link + 1] = temporary
    for _, flag in ipairs(LDFLAGS[mode]) do link[#link + 1] = flag end
    if options.verbose then
      io.stderr:write("luna ", table.concat(link, " "), "\n")
    end
    if not jobs.run({ link }, 1) then
      fs.remove(temporary)
      cleanup()
      fail(t("link failed (see the error above)"), "E0405")
    end
    local renamed, rename_err = fs.rename(temporary, output)
    if not renamed then
      fs.remove(temporary)
      cleanup()
      fail(rename_err, "E0001")
    end

    if not options.quiet then
      local info = fs.stat(output)
      io.stdout:write(t("built {output} ({target}, {mode}) {size} in {seconds} s", {
        output = output,
        target = (targets.label(target):gsub("%-", "/", 1)),
        mode = mode,
        size = size_text(info and info.size or 0),
        seconds = ("%.1f"):format(time.monotonic() - started),
      }), "\n  ", table.concat(details, " · "), "\n")
    end
  end
  cleanup()
end

local flags = {
  output = cli.path("-o, --output", t("output binary (default: dist/<name> in a project, the input without .lua "
    .. "in the current directory otherwise); one target only")),
  target = cli.strings("-t, --target", t("os/arch (linux/amd64, linux/arm64, linux/rv64), arch or triple; can be "
    .. "repeated; default: the host"), { placeholder = "target" }),
  optimize = cli.choice("-O, --optimize", t("what to optimize for (default: speed)"), { "speed", "size", "debug" }),
  quiet = cli.flag("-q, --quiet", t("no build report")),
  verbose = cli.flag("-v, --verbose", t("show each step and each compiler command")),
  no_lint = cli.flag("--no-lint", t("do not lint the program before compiling it")),
  offline = cli.flag("--offline", t("never use the network (an error for what must be fetched)")),
  -- The child that runs build.lua (luna.cmd.build.script): one request file.
  script = cli.string("--script", "", { hidden = true }),
}
-- build.lua's permissions (internals/specs/build-script.md).
for name, flag in pairs(require("luna.cmd.build.permissions").flags()) do flags[name] = flag end

local command = cli.command("build [input]", t("Compile a Lua program, or the project, into static executables"), flags,
    function(ctx)
      if ctx.flags.script and ctx.flags.script ~= "" then
        return require("luna.cmd.build.child").run(ctx.flags.script)
      end
      build({
        entry = ctx.args.input,
        output = ctx.flags.output,
        targets = ctx.flags.target,
        optimize = ctx.flags.optimize,
        quiet = ctx.flags.quiet,
        verbose = ctx.flags.verbose,
        lint = not ctx.flags.no_lint,
        offline = ctx.flags.offline,
        permissions = ctx.flags,
      })
    end):arg("input", t("the program's entry (default: the project's)"))
  :example("luna build app.lua -O size", t("a small binary of app.lua"))
  :example("luna build -t linux/arm64 -t linux/rv64", t("the project, for two targets"))
  :env("LUNA_CACHE_DIR", t("where the compiled runtime and @std objects are kept"))
  :env("XDG_CACHE_HOME", t("the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"))
  :epilog(t("Without an input file, builds the project (the nearest Luna.toml upwards): entry, output "
    .. "directory, optimization and targets come from its [build] section, and the options override them."))

-- The pipeline, for `luna run` of a project with native modules.
command.pipeline = build

return command

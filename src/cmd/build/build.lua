-- `luna build` (internals/specs/luna-build.md): the command and its pipeline.
--   options (+ Luna.toml) -> targets -> modules (bytecode) -> @std.embed
--   files -> per target: cached runtime and native @std objects -> link
local cli = require("@std.cli")
local fs = require("@std.fs")
local time = require("@std.time")
local tty = require("@std.tty")
local codegen = require("luna.cmd.build.codegen")
local embed = require("luna.cmd.build.embed")
local jobs = require("luna.cmd.build.jobs")
local progress = require("luna.cmd.build.progress")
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

local platforms = require("luna.cmd.build.platforms")
local from_cwd = require("luna.cmd.lib.paths").from_cwd

local function size_text(bytes)
  if bytes < 1024 then
    return ("%d B"):format(bytes)
  elseif bytes < 1024 * 1024 then
    return ("%d KB"):format(math.floor(bytes / 1024 + 0.5))
  end
  return ("%.1f MB"):format(bytes / (1024 * 1024))
end

-- The names of the steps, in the user's language (the ids and the weights go by kind).
local STEP_NAMES = { ["build.lua"] = "build.lua", resolve = t("resolve"), compile = t("compile"), link = t("link") }

-- options: {entry?, output?, optimize?, targets = {...}, quiet, verbose, scripts?}
-- (scripts: the results of build.lua already run, by target triple;
-- resolve: options of resolve.program, for luna test's program)
local function run_build(options)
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
  -- Every target's bundle before anything is compiled: a missing one never leaves half of a dist written.
  if not no_entry then
    for _, target in ipairs(chosen) do
      local _, bundle_message, bundle_code = runtime.bundle(target)
      if bundle_message then fail(bundle_message, bundle_code) end
    end
  end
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
    -- (Windows runs a program by its extension)
    if not no_entry and target.os == "windows" and not target.output:lower():match("%.exe$") then
      target.output = target.output .. ".exe"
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

  -- The output (internals/specs/build-output.md): the steps this build will do, weighted by what they cost the
  -- last time, a live line on a terminal and plain lines elsewhere.
  local started_all = time.monotonic()
  local script_api = require("luna.cmd.build.script")
  local has_script = project and script_api.path(project) and true
  local multi = #chosen > 1
  local depth = tty.is_terminal(io.stdout) and tty.colors(io.stdout) or 0
  local cache_dir = runtime.cache_dir()
  local costs_file = cache_dir and cache_dir .. "/build-costs.lua"
  -- (read as data: a file in the cache is never run)
  local costs = costs_file and progress.decode_costs(fs.read(costs_file)) or nil
  local function label_of(target) return (targets.label(target):gsub("%-", "/", 1)) end
  local plan = {}
  local function step(kind, target)
    plan[#plan + 1] = {
      id = kind .. ":" .. target.triple,
      kind = kind,
      name = multi and STEP_NAMES[kind] .. " " .. label_of(target) or STEP_NAMES[kind],
      weight = progress.weight(costs, kind),
    }
  end
  if has_script then
    for _, target in ipairs(chosen) do
      if not (options.scripts and options.scripts[target.triple]) then step("build.lua", target) end
    end
  end
  if not no_entry then
    for _, target in ipairs(chosen) do
      step("resolve", target)
      step("compile", target)
      step("link", target)
    end
  end
  local width = (depth > 0 and tty.size(io.stdout)) or 80
  local report = progress.new({
    live = depth > 0 and not options.verbose and progress.fits(width),
    depth = depth,
    width = width,
    quiet = options.quiet,
    plan = plan,
  })
  report:guard()
  local measured = {}
  local function took(kind, since)
    measured[kind] = math.max(measured[kind] or 0, time.monotonic() - since)
  end
  do
    local what
    if project then
      what = project.package.name .. (project.package.version and " " .. project.package.version or "")
    else
      what = entry
    end
    local aim = multi and t.plural("{n} target", "{n} targets", #chosen) or label_of(chosen[1])
    report:line(progress.header(table.concat({ what, mode, aim }, " · "), depth))
  end

  -- build.lua (internals/specs/build-script.md): once for each target, before
  -- anything is resolved or compiled. Project mode only.
  for _, target in ipairs(chosen) do
    target.script = options.scripts and options.scripts[target.triple]
    if project and not target.script then
      local id = "build.lua:" .. target.triple
      local began = time.monotonic()
      report:start(id, STEP_NAMES["build.lua"])
      -- (what the script prints goes to the terminal as it is)
      report:suspend()
      target.script = script_api.run(project, { target = target, mode = mode, flags = options.permissions })
      if has_script then
        took("build.lua", began)
        local run = target.script or {}
        local parts = {}
        if #(run.modules or {}) > 0 then
          parts[#parts + 1] = t.plural("{n} module", "{n} modules", #run.modules)
        end
        if #(run.installs or {}) > 0 then
          parts[#parts + 1] = t.plural("{n} file", "{n} files", #run.installs)
        end
        report:done(id, table.concat(parts, " · "))
      end
    end
  end

  -- What the scripts said they made (build.summary), once each, as lines for the terminal.
  local function script_summary(target)
    local spec = target.script and target.script.summary
    local summary = require("luna.cmd.build.summary")
    return spec and summary.check(spec) and summary.lines(spec, depth) or nil
  end
  local closing, shown = {}, {}
  local function add_closing(line)
    if not shown[line] then
      shown[line] = true
      closing[#closing + 1] = line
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
      if no_entry then
        local own = script_summary(target)
        if own then
          for _, line in ipairs(own) do add_closing(line) end
        else
          add_closing(progress.closing(t("installed {files} in {dir} ({target}, {mode})", {
            files = t.plural("{n} file", "{n} files", #installs),
            dir = base_dir,
            target = label_of(target),
            mode = mode,
          }), depth))
        end
      end
    end
    if no_entry then
      for _, line in ipairs(closing) do report:line(line) end
      report:close()
      return
    end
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
    -- What the target's system cannot run yet (src/cmd/build/platforms.lua), before anything is compiled.
    for _, name in ipairs(program.natives) do
      local reason = platforms.unsupported(target.os, name)
      if reason then
        cleanup()
        fail(t("@std.{module} cannot be used on {system} yet: {reason}", {
          module = name:match("^[^.]+"), system = target.os, reason = reason }), "E0413")
      end
    end
    if first then
      for _, warning in ipairs(program.warnings) do
        require("luna.cmd.lib.ui").warn(warning, "W0301")
      end
      -- The linter, before anything is compiled (internals/specs/luna-lint.md).
      local middleware = require("luna.cmd.lint.middleware")
      if options.lint ~= false and middleware.enabled(project) then
        local errors_depth = tty.colors(io.stderr)
        report:suspend()
        local errors = middleware.gate(entry, project or middleware.project(program.root), errors_depth)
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

  local made = {}
  -- One link per target; each output is written to a temporary next to it and
  -- published with rename: a failure never leaves a partial binary.
  for _, target in ipairs(chosen) do
    local resolve_id = "resolve:" .. target.triple
    local began = time.monotonic()
    report:start(resolve_id, STEP_NAMES.resolve)
    local program, main_c, details = prepare(target)
    took("resolve", began)
    report:done(resolve_id, table.concat(details, " · "))

    -- The objects: the runtime, the native @std modules and build.lua's natives. Each is a unit of the step.
    local compile_id = "compile:" .. target.triple
    began = time.monotonic()
    local std_modules, seen_module = {}, {}
    for _, name in ipairs(program.natives) do
      -- "fs.native" is compiled from lib/luna/std/fs/, like "json" from json/;
      -- "crypto.native.tls" is in crypto's object, linked once.
      local module = name:match("^[^.]+")
      if not seen_module[module] then
        seen_module[module] = true
        std_modules[#std_modules + 1] = module
      end
    end
    local units, finished = 1 + #std_modules + #program.build_natives, 0
    local function unit(label)
      report:work(label, finished / units)
      finished = finished + 1
    end
    report:start(compile_id, STEP_NAMES.compile)
    local objects = {}
    local object
    unit(t("compile runtime"))
    object, err, code = runtime.object(target, mode, { verbose = options.verbose })
    if not object then
      cleanup()
      fail(err, code)
    end
    objects[1] = object
    for _, module in ipairs(std_modules) do
      unit(t("compile {module} ◆", { module = "@std." .. module }))
      object, err, code = runtime.std_object(module, target, mode, { verbose = options.verbose })
      if not object then
        cleanup()
        fail(err, code)
      end
      objects[#objects + 1] = object
    end

    -- build.lua's native modules, the ones the program requires.
    local cxx = false
    local linked = {}
    for _, native in ipairs(program.build_natives) do
      unit(t("compile {module} ◆", { module = native.name }))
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

    took("compile", began)
    report:done(compile_id, t.plural("{n} object", "{n} objects", units))

    local link_id = "link:" .. target.triple
    began = time.monotonic()
    report:start(link_id, multi and STEP_NAMES.link .. " " .. label_of(target) or STEP_NAMES.link)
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
    for _, flag in ipairs(runtime.ldflags(target, mode)) do link[#link + 1] = flag end
    if options.verbose then
      io.stderr:write("luna ", table.concat(link, " "), "\n")
    end
    report:suspend()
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

    local info = fs.stat(output)
    local size = size_text(info and info.size or 0)
    took("link", began)
    report:done(link_id, size)
    made[#made + 1] = { path = output, size = size }
    for _, line in ipairs(script_summary(target) or {}) do add_closing(line) end
  end

  -- The end: what was built and how long it took, then what the build script said.
  local name
  if project then
    name = project.package.name .. (project.package.version and " " .. project.package.version or "")
  else
    name = basename(chosen[1].output)
  end
  report:line(progress.closing(t("built {name} in {seconds} s", {
    name = name,
    seconds = ("%.1f"):format(time.monotonic() - started_all),
  }), depth))
  for _, line in ipairs(progress.files(made, depth)) do report:line(line) end
  for _, line in ipairs(closing) do report:line(line) end
  report:close()
  if costs_file then
    fs.write(costs_file, progress.encode_costs(progress.merge(costs, measured)), { atomic = true })
  end
  cleanup()
end

-- The build, with the live line closed on any error nobody caught (a bug, a script's failure): the message
-- and the traceback come after a clean line. (`ui.fail` and `ui.warn` close it themselves, and a signal
-- through the reporter's guard.)
local function build(options)
  -- (Lua 5.1's xpcall passes no arguments: a closure)
  local ok, problem = xpcall(function() return run_build(options) end, function(message)
    progress.abort()
    return type(message) == "string" and debug.traceback(message, 2) or message
  end)
  if not ok then error(problem, 0) end
end

local flags = {
  output = cli.path("-o, --output", t("output binary (default: dist/<name> in a project, the input without .lua "
    .. "in the current directory otherwise); one target only")),
  target = cli.strings("-t, --target", t("os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, "
    .. "macos/amd64), arch or triple; can be repeated; default: the host"), { placeholder = "target" }),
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

-- `luna test` (internals/specs/luna-test.md, internals/specs/test-robust.md): the
-- command and its pipeline.
--   options (+ Luna.toml) -> files -> child processes (-j at a time, each
--   with a timeout) -> per-file blocks in discovery order -> summary
local cli = require("@std.cli")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local time = require("@std.time")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local from_cwd = require("luna.cmd.lib.paths").from_cwd
local child = require("luna.cmd.test.child")
local discover = require("luna.cmd.test.discover")
local internal = require("luna.internal")

-- User errors: message without a traceback and exit code 1.
local function fail(message, code)
  require("luna.cmd.lib.ui").fail("test", message, code)
end

-- options: {paths, filter?, jobs?, timeout?, watch, clear, update_snapshots,
-- bench, file?, report?, doc?, doc_only?} -> exit code (or never returns, with --watch)
local function test(options)
  local err
  if options.file then
    return child.run(options)
  end

  -- What to run: the files, the paths they were found under (watched for new
  -- test files) and the project's Luna.toml (nil outside a project). Project
  -- mode: no paths, the [test] section of the nearest Luna.toml.
  local function find_files()
    local project, project_file
    local paths = options.paths
    if #paths == 0 then
      local root = config.find(".")
      if root then
        local err, code
        project, err, code = config.load(root)
        if not project then
          fail(err, code)
        end
        project_file = root .. "/" .. config.FILE
        paths = {}
        -- Benchmarks are looked for in the whole project (bench/ is usual).
        for _, path in ipairs(options.bench and { "." } or project.test.paths) do
          local absolute = root .. "/" .. path
          if fs.exists(absolute) then -- a default that does not exist is fine
            paths[#paths + 1] = from_cwd(absolute)
          end
        end
      end
    end
    local files = {}
    if not (project and #paths == 0) then
      local err
      files, err = discover.files(paths, options.bench)
      if not files then
        fail(err, "E0611")
      end
    end
    return files, #paths > 0 and paths or { "." }, project, project_file
  end

  -- --doc-files (luna doc <file> --check): the paths are Lua sources whose
  -- doctests run, not test files.
  local files, test_paths, project, project_file
  if options.doc_files then
    files, test_paths = {}, { "." }
  else
    files, test_paths, project, project_file = find_files()
  end
  if options.doc_only then files = {} end

  -- build.lua (internals/specs/build-script.md): before the tests, for the
  -- host in debug; its modules reach each file's process.
  local generated
  if not options.doc_files and not options.doc_std then
    local root = config.find(".")
    local settings = root and config.load(root)
    if root then
      local ok, deps_err, deps_code = require("luna.cmd.deps.project").ensure(root,
        { offline = options.offline })
      if not ok then fail(deps_err, deps_code) end
    end
    -- a test file of another project (luna test ../other/tests/x_test.lua) loads that project's
    -- dependencies: its mirror is made too (the children use only a mirror luna sealed, D37)
    local internal = require("luna.internal")
    local ensured = { [root and fs.realpath(root) or ""] = true }
    for _, file in ipairs(files) do
      local absolute = fs.realpath(file)
      local file_root = absolute and internal.find_root((absolute:match("^(.*)/[^/]*$")) or "/")
      if file_root and not ensured[file_root] then
        ensured[file_root] = true
        local ok, deps_err, deps_code = require("luna.cmd.deps.project").ensure(file_root,
          { offline = options.offline })
        if not ok then fail(deps_err, deps_code) end
      end
    end
    if settings then
      generated = require("luna.cmd.build.script").run(settings, {
        target = { triple = require("luna.internal").host_triple() },
        mode = "debug",
        flags = options.permissions,
      })
    end
  end

  -- The project's doctests (luna.cmd.doc.doctest): one program per source
  -- file, run like a test file under the file's name. Only in project mode
  -- (or with --doc-only), not with --bench or --watch; --doc-std runs
  -- @std's (luna doc @std --check).
  local doc_programs, doc_names, doc_dir, doc_count = {}, {}, nil, 0
  local function add_doctests(m, root, guides, private)
    local found = require("luna.cmd.doc.doctest").collect(m, { root = root, guides = guides, private = private })
    if #found > 0 and not doc_dir then doc_dir = assert(fs.temp_dir({ prefix = "luna-doctest-" })) end
    -- A file luna test already runs as a test (an @example that is a test
    -- file) stays a test.
    local tests = {}
    for _, f in ipairs(files) do tests[fs.absolute(f) or f] = true end
    for _, entry in ipairs(found) do
      doc_count = doc_count + 1
      local program = doc_dir .. "/" .. doc_count .. ".lua"
      assert(fs.write(program, entry.program))
      local file = from_cwd(root .. "/" .. entry.file)
      if not doc_programs[file] and not tests[fs.absolute(file) or file] then
        files[#files + 1] = file
        doc_programs[file], doc_names[file] = program, entry.file
      end
    end
  end
  local doctests_on = project and
    require("luna.cmd.lint.levels").resolve(project.lint.levels)["doctest-failed"] ~= "allow"
  if options.doc_std then
    files = {}
    local model = require("luna.cmd.doc.model")
    local m, err, code = model.std()
    if not m then fail(err, code) end
    add_doctests(m, m.root)
    -- luna's guides (docs/), in luna's tree.
    local prefix = internal.prefix()
    if model.std_source() and fs.is_dir(prefix .. "/docs") then
      local ok, why, why_code = require("luna.cmd.doc.guides").check(prefix .. "/docs")
      if not ok then fail(why, why_code) end
      add_doctests({ modules = {}, types = {} }, prefix, prefix .. "/docs")
    end
  elseif options.doc_files then
    -- The model of the project (or the files' directory), only these files.
    local model = require("luna.cmd.doc.model")
    local absolute = {}
    for i, path in ipairs(options.paths) do
      absolute[i] = fs.realpath(path) or fail(t("{path}: no such Lua file", { path = path }), "E0716")
    end
    local root = config.find(absolute[1]:match("^(.*)/[^/]*$") or "/")
    local loaded, err, code
    if root then
      loaded, err, code = config.load(root)
      if not loaded then fail(err, code) end
    end
    local m
    m, err, code = model.build({
      project = loaded,
      dir = loaded and root or absolute[1]:match("^(.*)/[^/]*$"),
      files = absolute,
    })
    if not m then fail(err, code) end
    add_doctests(m, m.root)
  elseif doctests_on and not options.bench and not options.watch and (#options.paths == 0 or options.doc_only) then
    local doctest = require("luna.cmd.doc.doctest")
    local guides = project.root .. "/" .. (project.doc.guides or "docs")
    if doctest.likely(project.root, guides) then
      local ok, why, why_code = require("luna.cmd.doc.guides").check(guides, project.doc.language)
      if not ok then fail(why, why_code) end
      local m, err, code = require("luna.cmd.doc.model").build({ project = project })
      if not m then fail(err, code) end
      add_doctests(m, project.root, guides, project.doc.private)
    end
  end
  local function remove_programs()
    if doc_dir then fs.remove(doc_dir, { recursive = true }) end
    local native = package.loaded["luna.cmd.test.native"]
    if native then native.cleanup() end
  end
  local jobs = options.jobs or (project and project.test.jobs) or 0
  if jobs == 0 then
    -- The cores luna may use (taskset counts), less one, so the machine stays usable; the test
    -- driver (tests/run.lua) can ask for fewer with LUNA_TEST_JOBS (internals/specs/test-selection.md).
    jobs = math.max(1, internal.cpus() - 1)
    local cap = tonumber(env.get("LUNA_TEST_JOBS") or "")
    if cap and cap >= 1 then jobs = math.min(jobs, math.floor(cap)) end
  end
  local timeout = options.timeout or (project and project.test.timeout) or 60
  if options.bench then
    -- Benchmarks one at a time (parallel runs disturb the timings), and
    -- without a time limit unless one is given.
    jobs, timeout = 1, options.timeout or 0
  end
  if #files == 0 and not options.watch then
    io.stdout:write(options.bench and t("no benchmarks found") or t("no tests found"), "\n")
    return
  end

  -- "<passed> <failed> <skipped> <todo>\n" then name\0message\0 per failure;
  -- nil if the child never wrote it (it died or called os.exit before).
  local function parse_report(text)
    local passed, failed, skipped, todo, rest = (text or ""):match("^(%d+) (%d+) (%d+) (%d+)\n(.*)$")
    if not passed then
      return nil
    end
    local failures = {}
    for name, message in rest:gmatch("([^%z]*)%z([^%z]*)%z") do
      failures[#failures + 1] = { name = name, message = message }
    end
    return tonumber(passed), tonumber(failed), failures, tonumber(skipped), tonumber(todo)
  end

  -- Runs `list` (test files) and prints their blocks and a summary. With
  -- `trace`, each file's child records what it loads: the result maps each
  -- file to the set of absolute paths it loaded (itself included).
  -- -> all passed (boolean), traces
  -- What the linter finds on a failure's line (`file.lua:12: …`, the
  -- file relative to the test file's root), unless it is off.
  local middleware = options.lint ~= false and require("luna.cmd.lint.middleware")
  local function lint_helps(failure)
    local file, line = (failure.message or ""):match("^([^:\n]+%.lua):(%d+):")
    if not middleware or not file then return {} end
    local dir = fs.absolute(failure.file):match("^(.*)/[^/]*$")
    local root = internal.find_root(dir) or dir
    local path = file:sub(1, 1) == "/" and file or root .. "/" .. file
    if not fs.is_file(path) then return {} end
    local project = middleware.project(root)
    if not middleware.enabled(project) then return {} end
    return middleware.explain(path, tonumber(line), project)
  end

  local function run_files(list, trace)
    -- One slot per file, printed in discovery order as soon as it and every
    -- file before it are done, so the output does not depend on -j.
    local results = {}
    local started = time.monotonic()
    local self = internal.self_exe()
    local running = {} -- indexes of the files whose child runs
    local next_file, next_print = 1, 1
    local total_passed, total_failed, total_skipped, total_todo = 0, 0, 0, 0
    local summary = {}
    local traces = {}

    local function finish(index, result)
      local file = list[index]
      local slot = results[index]
      local output = result.stdout
      local passed, failed, failures, skipped, todo = parse_report(fs.read(slot.report))
      fs.remove(slot.report)
      if slot.program then fs.remove(slot.program) end
      if slot.trace then
        local loaded = {}
        for path in (fs.read(slot.trace) or ""):gmatch("[^\n]+") do
          loaded[path] = true
        end
        traces[file] = loaded
        fs.remove(slot.trace)
      end
      local how = result.code and t("code {code}", { code = result.code })
        or t("signal {signal}", { signal = result.signal })
      local extra
      if slot.timed_out then
        -- Whatever it reported before the kill is lost with the report.
        passed, failed, failures = 0, 1, {}
        extra = "[E0803] " .. t("timed out after {seconds} s", { seconds = timeout })
      elseif not passed then
        passed, failed, failures = 0, 1, {}
        extra = "[E0804] " .. t("exited without reporting ({how})", { how = how })
      elseif not result.ok and failed == 0 then
        failed = 1
        extra = "[E0802] " .. t("exited with {how}", { how = how })
      end
      failures = failures or {}
      if extra then
        failures[#failures + 1] = { name = file, message = extra }
        output = output .. ("  ✗ %s: %s\n"):format(file, extra)
      end
      slot.text = ("%s%s (%.2f s)\n%s"):format(index > 1 and "\n" or "", file, result.duration, output)
      slot.done = true
      total_passed = total_passed + passed
      total_failed = total_failed + failed
      total_skipped = total_skipped + (skipped or 0)
      total_todo = total_todo + (todo or 0)
      slot.failures = failures
    end

    -- Each file runs in its own process group (`group`): a timeout kills the
    -- whole tree, and Ctrl-C is forwarded to it. Its stdout and stderr are
    -- captured together, in order.
    local function start(index)
      local slot = { report = assert(fs.temp_file({ prefix = "luna-test-" })) }
      results[index] = slot
      local cmd = { self, "test", "--file", list[index], "--report", slot.report }
      local work_dir
      if doc_programs[list[index]] then
        -- Examples run in an empty directory of their own: what one
        -- writes (`fs.write("out.txt", …)`) never lands in the project.
        work_dir = assert(fs.temp_dir({ dir = doc_dir, prefix = "work-" }))
        cmd[4] = assert(fs.absolute(list[index]))
        cmd[#cmd + 1] = "--doc"
        cmd[#cmd + 1] = doc_programs[list[index]]
        cmd[#cmd + 1] = "--doc-name"
        cmd[#cmd + 1] = doc_names[list[index]]
      end
      if generated then
        cmd[#cmd + 1] = "--build"
        cmd[#cmd + 1] = generated.results
      end
      if options.filter then
        cmd[#cmd + 1] = "--filter"
        cmd[#cmd + 1] = options.filter
      end
      if options.update_snapshots then
        cmd[#cmd + 1] = "--update-snapshots"
      end
      if options.bench then
        cmd[#cmd + 1] = "--bench"
      end
      local spawn_options = { stdin = "null", stdout = "capture", stderr = "stdout", group = true, cwd = work_dir }
      if trace then
        slot.trace = assert(fs.temp_file({ prefix = "luna-trace-" }))
        spawn_options.env = { LUNA_TRACE = slot.trace }
      end
      -- A file that requires a native module of build.lua runs as a program
      -- of its own (luna.cmd.test.native); what it holds is its trace.
      local program = not options.bench and not doc_programs[list[index]]
        and require("luna.cmd.test.native").build(list[index], generated, options.permissions)
      if program then
        local source = fs.read(list[index])
        local only = source ~= nil and require("luna.cmd.test.scan").uses_only(source)
        cmd = { program.path, list[index], slot.report, only and "1" or "0", options.update_snapshots and "1" or "0",
          options.filter or "" }
        slot.program = program.path
        if slot.trace then
          assert(fs.write(slot.trace, table.concat(program.files, "\n") .. "\n"))
          spawn_options.env = nil
        end
      end
      -- The reach record (LUNA_REACH, a directory) of each file is a directory of its own, named by the file.
      local reach = env.get("LUNA_REACH")
      if reach and reach ~= "" then
        spawn_options.env = spawn_options.env or {}
        spawn_options.env.LUNA_REACH = reach .. "/" .. (list[index]:gsub("%%", "%%25"):gsub("/", "%%2F"))
      end
      slot.child = assert(process.spawn(cmd, spawn_options))
      slot.deadline = timeout > 0 and time.monotonic() + timeout or nil
      running[#running + 1] = index
    end

    while next_print <= #list do
      while #running < jobs and next_file <= #list do
        start(next_file)
        next_file = next_file + 1
      end
      -- Each running file gets a short wait in turn, which also drains its
      -- output; a file past its deadline is killed with its whole group.
      for i = #running, 1, -1 do
        local index = running[i]
        local slot = results[index]
        if slot.deadline and time.monotonic() >= slot.deadline and not slot.timed_out then
          slot.timed_out = true
          slot.child:kill("KILL")
        end
        local result = slot.child:wait(#running > 1 and 0.005 or 0.05)
        if result then
          process.kill(-slot.child.pid, "KILL") -- anything it left in its group goes too
          table.remove(running, i)
          finish(index, result)
          slot.child = nil
        end
      end
      -- Blocks and the summary follow discovery order, not completion order.
      while next_print <= #list and results[next_print] and results[next_print].done do
        local slot = results[next_print]
        io.stdout:write(slot.text)
        io.stdout:flush()
        for _, failure in ipairs(slot.failures) do
          summary[#summary + 1] = { file = list[next_print], name = failure.name, message = failure.message }
        end
        next_print = next_print + 1
      end
    end

    if #summary > 0 then
      local lines = { "", t("failures:") }
      for _, failure in ipairs(summary) do
        -- A file-level failure (syntax error, timeout, crash) is named after the file.
        lines[#lines + 1] = failure.name == failure.file and ("  " .. failure.file)
          or ("  %s › %s"):format(failure.file, failure.name)
        lines[#lines + 1] = "      " .. (failure.message:match("^[^\n]*") or "")
        for _, help in ipairs(lint_helps(failure)) do lines[#lines + 1] = "      = help: " .. help end
      end
      lines[#lines + 1] = "  = note: `luna --explain E0801`"
      io.stdout:write(table.concat(lines, "\n"), "\n")
    end
    local others = (total_skipped > 0 and t(", {n} skipped", { n = total_skipped }) or "")
      .. (total_todo > 0 and t(", {n} todo", { n = total_todo }) or "")
    local seconds = ("%.1f"):format(time.monotonic() - started)
    if options.bench then
      io.stdout:write("\n", t("{n} benchmark(s) in {files} file(s), {failed} failed ({seconds} s)",
        { n = total_passed, files = #list, failed = total_failed, seconds = seconds }), "\n")
    else
      io.stdout:write("\n", t("{n} test(s) in {files} file(s): {passed} passed, {failed} failed{others} ({seconds} s)",
        {
          n = total_passed + total_failed,
          files = #list,
          passed = total_passed,
          failed = total_failed,
          others = others,
          seconds = seconds,
        }), "\n")
    end
    io.stdout:flush()
    return total_failed == 0, traces
  end

  if not options.watch then
    local ok = run_files(files)
    remove_programs()
    if not ok then
      os.exit(1)
    end
    return
  end

  -- --- --watch (internals/specs/test-watch.md) ----------------------------------------------

  local tty = fs.stderr:is_terminal()
  local function separator(text)
    io.stdout:flush()
    io.stderr:write(tty and "\27[2m" or "", "── ", text, " ──", tty and "\27[0m" or "", "\n")
    io.stderr:flush()
  end

  local watcher = assert(fs.watch())
  local watched, watched_count = {}, 0
  -- Files count in the separator; the test paths (directories watched for new
  -- test files) do not.
  local function watch_path(path, opts)
    if not watched[path] and watcher:add(path, opts) then
      watched[path] = true
      if not (opts and opts.recursive) then
        watched_count = watched_count + 1
      end
    end
  end

  -- deps[absolute test file] = {absolute path = true}: what it loaded.
  local deps = {}
  local known = {} -- absolute test file -> the path to run it with
  local function run(list)
    if options.clear then
      io.stdout:write("\27[2J\27[H")
    end
    local _, traces = run_files(list, true)
    for file, loaded in pairs(traces) do
      local absolute = assert(fs.absolute(file))
      deps[absolute] = loaded
      known[absolute] = file
      loaded[absolute] = true
      for path in pairs(loaded) do
        watch_path(path)
      end
    end
    separator(t.plural("watching {n} file", "watching {n} files", watched_count))
  end

  local function watch_test_paths()
    for _, path in ipairs(test_paths) do
      watch_path(path, { recursive = true })
    end
    if project_file then
      watch_path(project_file)
    end
  end

  -- build.lua and what its last run read (internals/specs/build-script.md): a
  -- change runs the script again and every test file after it.
  local script = require("luna.cmd.build.script")
  local script_paths, results_file, results_mtime = {}, nil, nil
  local function watch_script()
    local root = config.find(".")
    local settings = root and config.load(root)
    if not settings then return end
    local path = script.path(settings)
    if path then
      script_paths[path] = true
      watch_path(path)
    end
    results_file = results_file or script.results_file(settings, internal.host_triple(), "debug")
    local info = results_file and fs.stat(results_file)
    if info and info.mtime ~= results_mtime then
      results_mtime = info.mtime
      local made = require("luna.cmd.build.results").load(results_file)
      for _, item in ipairs(made and script.watched(made, settings.root) or {}) do
        script_paths[item.path] = true
        watch_path(item.path, { recursive = item.recursive })
      end
    end
  end

  -- Runs build.lua again; a failure (it ends the process, as luna test's
  -- first run does) is reported and the old results stay.
  local function run_script()
    local root = config.find(".")
    local settings = root and config.load(root)
    if not settings then return end
    local exit = os.exit
    os.exit = function(code) error({ exit = code }, 0) end
    local ok, made = pcall(script.run, settings, {
      target = { triple = internal.host_triple() }, mode = "debug", flags = options.permissions })
    os.exit = exit
    if ok then
      generated = made
    elseif type(made) ~= "table" then
      error(made, 0)
    end
    watch_script()
  end

  watch_test_paths()
  watch_script()
  run(files)
  while true do
    -- A file can be watched twice (from a trace, absolute, and under a test
    -- path): one event per absolute path.
    local events, unique = {}, {}
    for _, event in ipairs(assert(watcher:wait())) do
      local absolute = assert(fs.absolute(event.path))
      -- luna's copy of what build.lua made is not a change of the project.
      if not unique[absolute] and not (absolute .. "/"):find("/%.luna/") then
        unique[absolute] = true
        events[#events + 1] = { path = absolute, kind = event.kind }
      end
    end
    local everything, to_run, seen = false, {}, {}
    local function add(absolute)
      if not seen[absolute] and known[absolute] then
        seen[absolute] = true
        to_run[#to_run + 1] = known[absolute]
      end
    end
    local rebuilt = false
    for _, event in ipairs(events) do
      local absolute = event.path
      if script_paths[absolute] then rebuilt = true end
      if absolute == project_file then
        everything = true
      elseif event.kind == "remove" and known[absolute] then
        deps[absolute], known[absolute] = nil, nil
      elseif event.kind == "create" and discover.is_test(absolute:match("[^/]*$")) then
        known[absolute] = from_cwd(absolute)
        add(absolute)
      end
      for file, loaded in pairs(deps) do
        if loaded[absolute] then
          add(file)
        end
      end
    end
    local what = #events == 1 and ({
        create = t("{path} created", { path = from_cwd(events[1].path) }),
        modify = t("{path} changed", { path = from_cwd(events[1].path) }),
        remove = t("{path} removed", { path = from_cwd(events[1].path) }),
      })[events[1].kind]
      or t.plural("{n} file changed", "{n} files changed", #events)
    if rebuilt or everything then run_script() end
    if rebuilt or everything then
      files, test_paths, project, project_file = find_files()
      watch_test_paths()
      to_run = files
    else
      -- Discovery order: sorted bytewise, as discovery does.
      table.sort(to_run)
    end
    if #to_run == 0 then
      separator(what .. ": " .. t("nothing to run"))
    else
      separator(what .. ": " .. t.plural("{n} test file", "{n} test files", #to_run))
      run(to_run)
    end
  end
end

local flags = {
  filter = cli.string("--filter", t("run only the tests whose full name (\"group > test\") matches the Lua pattern"),
    { placeholder = "pattern" }),
  jobs = cli.int("-j, --jobs", t("files in parallel (default: [test] jobs, or the cores)"), { min = 0 }),
  timeout = cli.int("--timeout", t("kill a file after this many seconds, 0 = never (default: [test] timeout, "
    .. "or 60)"), { min = 0, placeholder = "s" }),
  watch = cli.flag("--watch", t("keep running: after the first run, re-run the test files that load a changed "
    .. "file (and new test files)")),
  clear = cli.flag("--clear", t("with --watch, clear the screen before each run")),
  update_snapshots = cli.flag("--update-snapshots", t("rewrite the snapshots (test.snapshot) that differ")),
  bench = cli.flag("--bench", t("run the benchmarks (*_bench.lua, bench_*.lua; @std.bench) instead of the "
    .. "tests, one file at a time")),
  -- A child process runs one file and leaves its counts in the report.
  no_lint = cli.flag("--no-lint", t("do not ask the linter about the failures")),
  offline = cli.flag("--offline", t("never use the network (an error for what must be fetched)")),
  file = cli.string("--file", "", { hidden = true }),
  report = cli.string("--report", "", { hidden = true }),
  doc = cli.string("--doc", "", { hidden = true }),
  -- The results of build.lua, for the file a child runs.
  build = cli.string("--build", "", { hidden = true }),
  -- luna doc --check: only the project's doctests.
  doc_only = cli.flag("--doc-only", "", { hidden = true }),
  doc_std = cli.flag("--doc-std", "", { hidden = true }),
  -- luna doc <file> --check: the doctests of these Lua files.
  doc_files = cli.flag("--doc-files", "", { hidden = true }),
  doc_name = cli.string("--doc-name", "", { hidden = true }),
}
-- build.lua's permissions (internals/specs/build-script.md).
for name, flag in pairs(require("luna.cmd.build.permissions").flags()) do flags[name] = flag end

return cli.command("test [paths]...", t("Run the tests (@std.test)"), flags, function(ctx)
    local flags = ctx.flags
    return test({
      paths = ctx.args.paths,
      filter = flags.filter,
      jobs = flags.jobs,
      timeout = flags.timeout,
      watch = flags.watch,
      clear = flags.clear,
      update_snapshots = flags.update_snapshots,
      bench = flags.bench,
      file = flags.file,
      report = flags.report,
      doc = flags.doc,
      build = flags.build,
      doc_only = flags.doc_only,
      doc_std = flags.doc_std,
      doc_files = flags.doc_files,
      doc_name = flags.doc_name,
      lint = not flags.no_lint,
      offline = flags.offline,
      permissions = flags,
    })
  end):arg("paths", t("test files and directories (default: the project's [test] paths, or .)"))
  :together("file", "report")
  :exclusive("bench", "watch")
  :exclusive("bench", "update_snapshots")
  :check(function(ctx) return not ctx.flags.clear or ctx.flags.watch, t("--clear needs --watch") end)
  :example("luna test --filter 'json > decode'", t("only some tests"))
  :example("luna test -j 8 --timeout 10", t("8 files at a time, 10 s each"))
  :epilog(t("In a directory it looks for test_*.lua and *_test.lua, recursively and without entering hidden "
    .. "directories; a file given explicitly runs even if it does not match. Each file runs in its own "
    .. "process, as with `luna run`."))

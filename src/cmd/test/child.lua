-- `luna test --file <file> --report <path>`: runs a test file in this
-- process, with the same state as `luna run` (package.path, arg), and
-- leaves "<passed> <failed> <skipped> <todo>" in the report. If the process
-- dies earlier, the report stays empty and the parent counts the file as
-- failed. With --bench the file holds benchmarks (@std.bench): "passed"
-- counts the benchmarks that ran. With --doc the file is a source file and
-- the program is its doctests (luna.cmd.doc.doctest), under its name.
local fs = require("@std.fs")
local internal = require("luna.internal")

local child = {}

-- Traceback without the frames of luna test (everything after the xpcall
-- that runs the file).
local function traceback(err)
  local trace = debug.traceback(tostring(err), 2)
  return (trace:gsub("\n%s*%[C%]: in function 'xpcall'.*$", ""))
end

-- options: {file, report, filter, update_snapshots, bench, doc}
function child.run(options)
  local file = options.file
  arg = { [0] = file }
  if options.build and options.build ~= "" then require("luna.cmd.build.inject").install(options.build) end
  local test = require("@std.test")
  test._state.filter = options.filter
  test._state.file = file
  test._state.update_snapshots = options.update_snapshots or false
  local bench
  if options.bench then
    bench = require("@std.bench")
    bench._configure({ filter = options.filter })
  elseif not options.doc then
    -- Tests run as they are declared: whether the file uses test.only
    -- must be known before it runs (luna.cmd.test.scan).
    local source = fs.read(file)
    test._state.only = source ~= nil and require("luna.cmd.test.scan").uses_only(source)
  end

  -- Same as `luna run` (src/cmd/run/run.c): modules next to the file and in
  -- its lib/, no C modules, chunknames relative to the project root (or
  -- to the file's directory).
  local chunk, err
  local path = fs.realpath(file)
  if path then
    local dir = path:match("^(.*)/[^/]*$")
    dir = dir == "" and "/" or dir
    local project = internal.find_root(dir)
    local root = project or dir
    internal.use_root(root, dir)
    -- In a project, tests also see the modules next to the entry
    -- (src/ and src/lib/ by default), which is what they test.
    local settings
    if project then
      settings, err = require("luna.cmd.lib.config").load(project)
      if settings and settings.build.entry then
        local entry_dir = (project .. "/" .. settings.build.entry):match("^(.*)/[^/]*$")
        package.path = ("%s;%s/?.lua;%s/lib/?.lua"):format(package.path, entry_dir, entry_dir)
      end
    end
    if not err and options.doc then
      -- The doctests have the file's lines: their chunkname is the file's.
      local program
      program, err = fs.read(options.doc)
      if program then chunk, err = loadstring(program, "@" .. (options.doc_name or path:sub(#root + 2))) end
    elseif not err then
      chunk, err = internal.loadfile(path, root)
    end
  else
    chunk, err = loadfile(file)
  end
  if chunk then
    local ok, trace = xpcall(chunk, traceback)
    err = not ok and trace or nil
  end
  if err then
    test._report(file, false, err)
  end
  if not bench then
    test._finish()
  end

  local state = test._state
  local passed = bench and bench._count or state.passed
  local report = { passed, " ", state.failed, " ", state.skipped, " ", state.todo, "\n" }
  -- Each failure as name and message, NUL-terminated (neither contains
  -- one), for the parent's summary.
  for _, failure in ipairs(state.failures) do
    report[#report + 1] = failure.name .. "\0" .. tostring(failure.message) .. "\0"
  end
  assert(fs.write(options.report, table.concat(report)))
  io.stdout:flush()
  os.exit(state.failed == 0 and 0 or 1)
end

return child

-- The test driver (tests/README.md): runs suites by name, each with its time,
-- and a summary. Every suite runs luna with an empty environment (`env -i`, in
-- its own script): what luna needs, it carries. Run it as `luna task smoke`,
-- `xmake smoke` or `luna run tests/run.lua [options] [selection...]`.
--
-- Usage: luna task smoke -- [options] [selection...]
--   (no arguments)   the tests the working tree's changes reach: what each item used when it last
--               ran (build/tests/reach/), a few narrow rules for what no trace sees, and the
--               suite rules (tests/lib/suites.lua) for an item that never ran
--   selection   a suite (compiler tools run test watch build project deps luals lint fmt lsp
--               doc repl bridge graph std cross), a suite with items (std:yaml,html  cross:yaml), or
--               a profile: quick (every suite but cross) or all. Only when asked for
--   --changed [ref]  the tests the changes since ref reach (default HEAD), staged or not, and
--               new files under tests/ and src/; with a selection, both
--   --why[=short]  print each chosen test with every changed path that chose it, grouped by cause,
--               and run nothing (--why=all is the same; =short keeps the first two)
--   --list      the suites and profiles
--   -n          print what would run, and run nothing
--   -v          print each suite's output as it runs (it always goes to
--               build/tests/logs/<suite>.log; failures show their lines)
--   LUNA=<path> tests another luna (default: the one running the driver)
--   LUNA_TEST_JOBS=N  at most N test files at once (default: the cores allowed, less one)
package.path = "./tests/lib/?.lua;" .. package.path
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local time = require("@std.time")
local tty = require("@std.tty")
local reach = require("reach")
local suites = require("suites")

-- git is how the changes are found: without it (or outside a repository) the driver says so, and
-- explicit selections still work from the current directory.
local git_top = process.run({ "git", "rev-parse", "--show-toplevel" }, { stderr = "null" })
local git_ok = git_top ~= nil and git_top.code == 0
local root = git_ok and git_top.stdout:gsub("\n$", "") or fs.absolute(".")
if not fs.is_dir(root .. "/tests") then root = fs.absolute(".") end
local logs = root .. "/build/tests/logs"

local color = tty.is_terminal(io.stdout)
local function paint(code, text) return color and ("\27[" .. code .. "m" .. text .. "\27[0m") or text end
local function bold(text) return paint("1", text) end
local function yellow(text) return paint("1;33", text) end
local function green(text) return paint("1;32", text) end
local function red(text) return paint("1;31", text) end
local function dim(text) return paint("2", text) end

local function usage()
  local out = {}
  for line in (fs.read(root .. "/tests/run.lua") or ""):gmatch("[^\n]+") do
    if out[1] or line:find("^%-%- Usage:") then
      if not line:find("^%-%-") then break end
      out[#out + 1] = (line:gsub("^%-%- ?", ""))
    end
  end
  print(table.concat(out, "\n"))
end

local function list()
  print(bold("suites"))
  for _, suite in ipairs(suites.ALL) do print(("  %-9s %s"):format(suite, suites.DESCRIPTIONS[suite])) end
  print(bold("without arguments"))
  print("  the tests the working tree's changes reach (--why says which and why)")
  print(bold("profiles (only when asked for)"))
  print(("  %-9s %s"):format("quick", "every suite but cross"))
  print(("  %-9s %s"):format("all", "every suite"))
  print(bold("items"))
  print("  std:<module,...> and cross:<module,...> run only those @std modules")
end

local function die(message)
  io.stderr:write("tests/run.lua: ", message, "\n")
  os.exit(2)
end

-- Paths changed since `ref`. New files count inside the directories the repository tracks (ignored
-- ones never do); a new file at the root or in a directory git does not know is a person's own (notes,
-- local tools), not part of luna, until it is added.
local function changed_paths(ref)
  local seen, list_ = {}, {}
  local function collect(cmd, keep)
    local result, message = process.run(cmd, { cwd = root, stderr = "capture" })
    if not result then
      die("the changes are found with git, which is not available (" .. tostring(message) ..
        "): name the suites to run instead (--list)")
    elseif result.code ~= 0 then
      die("`" .. table.concat(cmd, " ") .. "` failed: " .. (result.stderr or ""):gsub("%s+$", ""))
    end
    for line in result.stdout:gmatch("[^\n]+") do
      if not seen[line] and (not keep or keep(line)) then
        seen[line] = true
        list_[#list_ + 1] = line
      end
    end
  end
  collect({ "git", "diff", "--name-only", "--no-renames", ref, "--" })
  local tracked = {}
  local dirs = process.run({ "git", "ls-tree", "--name-only", "-d", "HEAD" }, { cwd = root, stderr = "capture" })
  for dir in (dirs and dirs.code == 0 and dirs.stdout or ""):gmatch("[^\n]+") do tracked[dir] = true end
  collect({ "git", "ls-files", "--others", "--exclude-standard" }, function(path)
    local top = path:match("^([^/]+)/")
    return top ~= nil and tracked[top] == true
  end)
  table.sort(list_)
  return list_
end

local function duration(seconds)
  local ms = math.floor(seconds * 1000)
  if ms >= 60000 then return ("%dm %02ds"):format(math.floor(ms / 60000), math.floor(ms % 60000 / 1000)) end
  return ("%d.%d s"):format(math.floor(ms / 1000), math.floor(ms % 1000 / 100))
end

-- How a suite runs: the scripts (suites.RUNNERS) and the environment its driver adds.
local SCRIPTS = {}
for suite, scripts in pairs(suites.RUNNERS) do SCRIPTS[suite] = { unpack(scripts) } end
-- (the binaries of the machine's own architecture run in `std`, the others, under qemu, in `cross`)
local host_target = "linux/" .. env.arch
local others = {}
for _, target in ipairs({ "linux/amd64", "linux/arm64", "linux/rv64" }) do
  if target ~= host_target then others[#others + 1] = target end
end
SCRIPTS.std.vars = { LUNA_TEST_TARGETS = host_target }
SCRIPTS.cross.vars = { LUNA_TEST_TARGETS = table.concat(others, " ") }

-- The test files `luna test` finds under a directory, as it finds them (src/cmd/test/discover.lua):
-- test_*.lua and *_test.lua, recursively, skipping hidden names and the directories that are
-- projects of their own.
local function test_files(dir)
  local found = {}
  local function walk(path)
    local names = fs.list(root .. "/" .. path)
    for _, name in ipairs(names or {}) do
      if name:sub(1, 1) ~= "." then
        local child = path .. "/" .. name
        local info = fs.stat(root .. "/" .. child)
        if info and info.type == "dir" then
          if not fs.is_file(root .. "/" .. child .. "/Luna.toml") then walk(child) end
        elseif info and info.type == "file" and (name:match("^test_.*%.lua$") or name:match("_test%.lua$")) then
          found[#found + 1] = child
        end
      end
    end
  end
  walk(dir)
  return found
end

local function all_items()
  return suites.items({
    tests = test_files,
    exists = function(path) return fs.is_file(root .. "/" .. path) end,
  })
end

local store = root .. "/build/tests/reach"
local run_dir = root .. "/build/tests/reach-run"

-- The fresh maps: what each item reached when it last ran, if the item is still the one that ran.
local function load_maps(items)
  local maps, partial, missing, stale = {}, {}, 0, 0
  for _, item in ipairs(items) do
    local map = reach.load(store, suites.key(item.id))
    if not map then
      missing = missing + 1
    elseif map.sha ~= reach.sha(root .. "/" .. item.id) then
      stale = stale + 1
    else
      maps[item.id] = map.paths
      partial[item.id] = map.partial or nil
    end
  end
  return maps, missing, stale, partial
end

-- The luna that ran a test, as the build cache tells two apart: its size and mtime.
local function luna_id(luna)
  local info = fs.stat(luna)
  return info and ("%d-%d"):format(info.size, math.floor(info.mtime)) or "unknown"
end

-- Runs under `nice` (the machine stays usable) when there is one.
local function spawn(cmd, opts)
  local niced = { "nice", "-n", "10" }
  for _, word in ipairs(cmd) do niced[#niced + 1] = word end
  return process.spawn(niced, opts) or assert(process.spawn(cmd, opts))
end

-- Runs a suite; its output goes to the log (and to the screen with -v). -> status
local function run_suite(entry, verbose, luna)
  local spec = SCRIPTS[entry.suite]
  local log = assert(fs.open(logs .. "/" .. entry.suite .. ".log", "w"))
  local status = 0
  local record = run_dir .. "/" .. entry.suite
  assert(fs.remove(record, { recursive = true }))
  assert(fs.mkdir(record, { parents = true }))
  for _, script in ipairs(spec) do
    local cmd = { "sh", script }
    for _, item in ipairs(entry.files or entry.items) do cmd[#cmd + 1] = item end
    local vars = { LUNA = luna }
    vars.LUNA_REACH = record
    vars.LUNA_TEST_JOBS = tostring(math.max(1, env.cpus() - 1))
    for name, value in pairs(spec.vars or {}) do vars[name] = value end
    local child = assert(spawn(cmd, { cwd = root, env = vars, stdout = "pipe", stderr = "stdout" }))
    for line in child:lines() do
      log:write(line, "\n")
      if verbose then io.stdout:write(line, "\n") end
    end
    local result = child:wait()
    if not (result and result.ok) then
      status = result and result.code or 1
      break -- as `a && b` in the shell
    end
  end
  log:close()
  return status
end

-- What a finished suite says about the items it ran: their maps are kept when it passed (what a
-- failed run reached proves nothing), and dropped when it failed, so they run again.
local function record_maps(entry, status, luna)
  local record = run_dir .. "/" .. entry.suite
  local real = assert(fs.realpath(root))
  local id = luna_id(luna)
  local function exists(path) return fs.is_file(root .. "/" .. path) end
  -- a run that skipped tests proves less: the maps of those items say so (and the selection widens)
  local skipped, loose = suites.skipped(fs.read(logs .. "/" .. entry.suite .. ".log") or "", entry.record)
  for _, item in ipairs(entry.record) do
    local key = suites.key(item)
    local lines = status == 0 and reach.collect(record, key) or {}
    if #lines == 0 then
      reach.drop(store, key)
    else
      reach.save(store, key, {
        sha = reach.sha(root .. "/" .. item) or "",
        luna = id,
        paths = reach.resolve(lines, real, exists),
        partial = skipped[item] or loose or nil,
      })
    end
  end
  fs.remove(record, { recursive = true })
end

local function is_suite_token(text)
  local suite = text:match("^([^:]*)")
  if text == "quick" or text == "all" then return true end
  for _, name in ipairs(suites.ALL) do
    if name == suite then return true end
  end
  return false
end

-- The plan: per suite, what to run (the `files` of items, or the whole suite) and which items'
-- maps it records afterwards. `explicit` is the selection given on the command line, `chosen`
-- the items the changes reach.
local function build_plan(explicit, chosen, items)
  local by_suite = {}
  local function entry(suite)
    if not by_suite[suite] then by_suite[suite] = { suite = suite, ids = {} } end
    return by_suite[suite]
  end
  for _, e in ipairs(explicit:plan()) do
    local this = entry(e.suite)
    if e.suite == "cross" then
      this.modules = e.items
      this.whole = #e.items == 0
    elseif #e.items == 0 then
      this.whole = true
    else
      for _, item in ipairs(items) do
        if item.suite == e.suite and suites.module(item.id) then
          for _, module in ipairs(e.items) do
            if suites.module(item.id) == module then this.ids[item.id] = true end
          end
        end
      end
      this.modules = e.items
    end
  end
  for _, e in ipairs(chosen) do
    local this = entry(e.suite)
    for _, id in ipairs(e.files) do this.ids[id] = true end
  end
  local plan = {}
  for _, suite in ipairs(suites.ALL) do
    local this = by_suite[suite]
    if this then
      local ids = {}
      for id in pairs(this.ids) do ids[#ids + 1] = id end
      table.sort(ids)
      local out = { suite = suite, items = {}, record = {} }
      if this.whole then
        for _, item in ipairs(items) do
          if item.suite == suite then out.record[#out.record + 1] = item.id end
        end
      elseif suite == "cross" then
        out.items = this.modules or {}
      else
        out.files = ids
        out.record = ids
        -- a module that has no test file of its own enumerated: let the script say so
        for _, module in ipairs(this.modules or {}) do
          local known = false
          for _, id in ipairs(ids) do known = known or suites.module(id) == module end
          if not known then out.files[#out.files + 1] = module end
        end
      end
      plan[#plan + 1] = out
    end
  end
  return plan
end

local function label_of(entry)
  if entry.files then
    return ("%s (%d item%s)"):format(entry.suite, #entry.files, #entry.files == 1 and "" or "s")
  end
  return suites.label(entry)
end

-- Did the change of a file touch a comment line (where @std's docs and examples are)? A file git
-- cannot diff (a new one) counts as yes.
local function comments_changed(ref)
  return function(path)
    local result = process.run({ "git", "diff", "-U0", ref, "--", path }, { cwd = root, stderr = "null" })
    local out = result and result.stdout or ""
    if out == "" then return true end
    local in_hunk = false
    for line in out:gmatch("[^\n]+") do
      if line:sub(1, 2) == "@@" then
        in_hunk = true
      elseif in_hunk and (line:sub(1, 1) == "+" or line:sub(1, 1) == "-") and line:sub(2):match("^%s*%-%-") then
        return true
      end
    end
    return false
  end
end

local function print_why(result, paths, ref, counts, short)
  print(bold(("%d path(s) changed since %s"):format(#paths, ref)))
  for _, path in ipairs(paths) do print("  " .. path) end
  if #result.items == 0 then
    print(bold("they reach no test"))
  else
    print(bold(("the %d test(s) they reach"):format(#result.items)))
    for _, item in ipairs(result.items) do
      if short then
        local shown = {}
        for i = 1, math.min(#item.why, 2) do shown[i] = item.why[i] end
        local more = #item.why > 2 and (" +" .. (#item.why - 2) .. " more") or ""
        print(("  %-8s %s  %s"):format(item.suite, item.id, dim("<- " .. table.concat(shown, ", ") .. more)))
      else
        print(("  %-8s %s"):format(item.suite, item.id))
        for _, line in ipairs(suites.why_lines(item.why)) do print(dim("             <- " .. line)) end
      end
    end
  end
  for _, miss in ipairs(result.unreached) do
    print(yellow("  no test reaches " .. miss.path) .. " (" .. miss.note .. ")")
  end
  if counts.missing + counts.stale > 0 then
    print(dim(("%d item(s) have no current map (%d never ran, %d changed since): the suite rules choose for them")
      :format(
        counts.missing + counts.stale, counts.missing, counts.stale)))
  end
end

local function main(argv)
  local selection = suites.selection()
  local verbose, dry, use_changed, ref, why, asked, short = false, false, false, "HEAD", false, false, false
  local i = 1
  while i <= #argv do
    local a = argv[i]
    if a == "-h" or a == "--help" then
      usage()
      return 0
    elseif a == "--list" then
      list()
      return 0
    elseif a == "-v" then
      verbose = true
    elseif a == "-n" then
      dry = true
    elseif a == "--why" or a == "--why=all" then
      why = true
    elseif a == "--why=short" then
      why, short = true, true
    elseif a == "--changed" then
      use_changed = true
      local nxt = argv[i + 1]
      if nxt and nxt:sub(1, 1) ~= "-" and not is_suite_token(nxt) then
        ref = nxt
        i = i + 1
      end
    elseif a:sub(1, 1) == "-" then
      die("unknown option " .. a)
    else
      local ok, problem = selection:add(a)
      if not ok then die(problem) end
      asked = true
    end
    i = i + 1
  end
  -- Without a selection, the changes decide.
  if not asked then use_changed = true end

  local items = all_items()
  local chosen, unreached = {}, {}
  if use_changed then
    local paths = changed_paths(ref)
    if #paths == 0 and not asked then
      print("no changes since " .. ref .. ": nothing to test")
      return 0
    end
    local maps, missing, stale, partial = load_maps(items)
    local result = suites.select({
      changed = paths,
      items = items,
      maps = maps,
      partial = partial,
      text = function(id) return fs.read(root .. "/" .. id) end,
      comments_changed = comments_changed(ref),
    })
    if why then
      print_why(result, paths, ref, { missing = missing, stale = stale }, short)
      return 0
    end
    chosen, unreached = suites.plan(result), result.unreached
    for _, miss in ipairs(unreached) do
      print(yellow("no test reaches " .. miss.path) .. dim(" (" .. miss.note .. ")"))
    end
  elseif why then
    die("--why explains what changes reach: use it without a selection, or with --changed")
  end

  local plan = build_plan(selection, chosen, items)
  if #plan == 0 then
    print("the changes reach no test: nothing to test")
    return 0
  end

  if dry then
    for _, entry in ipairs(plan) do print(label_of(entry)) end
    return 0
  end

  local luna = env.get("LUNA") or env.executable()
  assert(fs.mkdir(logs, { parents = true }))
  local summary, failed = {}, 0
  local start_all = time.monotonic()
  for _, entry in ipairs(plan) do
    local label = label_of(entry)
    print(yellow("✿ " .. label) .. " " .. dim(suites.DESCRIPTIONS[entry.suite]))
    local start = time.monotonic()
    local status = run_suite(entry, verbose, luna)
    if entry.suite ~= "cross" then record_maps(entry, status, luna) end
    local elapsed = duration(time.monotonic() - start)
    if status == 0 then
      print(green("✔ " .. label) .. " in " .. elapsed)
      summary[#summary + 1] = ("  %s %-28s %s"):format(green("✔"), label, elapsed)
    else
      failed = failed + 1
      print(red("✘ " .. label) .. " in " .. elapsed)
      if not verbose then
        local shown, tail = 0, 0
        local number = 0
        for line in (fs.read(logs .. "/" .. entry.suite .. ".log") or ""):gmatch("[^\n]*") do
          number = number + 1
          if line:find("^FAIL") or line:find("✗", 1, true) or line:find("^error") or line:find("failed$") then
            tail = 5
          end
          if tail > 0 and shown < 60 then
            print("    " .. number .. ":" .. line)
            shown = shown + 1
            tail = tail - 1
          end
        end
        print("    " .. dim("full log: build/tests/logs/" .. entry.suite .. ".log"))
      end
      summary[#summary + 1] = ("  %s %-28s %s"):format(red("✘"), label, elapsed)
    end
  end
  print()
  print(table.concat(summary, "\n"))
  local total = duration(time.monotonic() - start_all)
  if failed == 0 then
    print(green(("✔ %d suite(s) passed"):format(#plan)) .. " in " .. total)
    return 0
  end
  print(red(("✘ %d of %d suite(s) failed"):format(failed, #plan)) .. " in " .. total)
  return 1
end

os.exit(main({ ... }))

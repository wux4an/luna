-- The test driver (tests/README.md): runs suites by name, each with its time,
-- and a summary. Every suite runs luna with an empty environment (`env -i`, in
-- its own script): what luna needs, it carries. Run it as `luna task smoke`,
-- `xmake smoke` or `luna run tests/run.lua [options] [selection...]`.
--
-- Usage: luna task smoke -- [options] [selection...]
--   selection   a suite (compiler tools run test watch build project deps luals lint fmt lsp
--               doc repl bridge std cross), a suite with items (std:yaml,html  cross:yaml), or
--               a profile: quick (every suite but cross; the default) or all
--   --changed [ref]  the suites affected by the files changed since ref
--               (default HEAD), staged or not, and new files under tests/
--               and src/std/
--   --list      the suites and profiles
--   -n          print what would run, and run nothing
--   -v          print each suite's output as it runs (it always goes to
--               build/tests/logs/<suite>.log; failures show their lines)
--   LUNA=<path> tests another luna (default: the one running the driver)
package.path = "./tests/lib/?.lua;" .. package.path
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local time = require("@std.time")
local tty = require("@std.tty")
local suites = require("suites")

local root = process.run({ "git", "rev-parse", "--show-toplevel" }, { stderr = "null" }).stdout:gsub("\n$", "")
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
  print(bold("profiles"))
  print(("  %-9s %s"):format("quick", "every suite but cross (the default)"))
  print(("  %-9s %s"):format("all", "every suite"))
  print(bold("items"))
  print("  std:<module,...> and cross:<module,...> run only those @std modules")
end

local function die(message)
  io.stderr:write("tests/run.lua: ", message, "\n")
  os.exit(2)
end

-- Paths changed since `ref`: new files count where new code appears (tests and @std modules).
local function changed_paths(ref)
  local seen, list_ = {}, {}
  local function collect(cmd)
    local result = process.run(cmd, { cwd = root, stderr = "null" })
    for line in (result and result.stdout or ""):gmatch("[^\n]+") do
      if not seen[line] then
        seen[line] = true
        list_[#list_ + 1] = line
      end
    end
  end
  collect({ "git", "diff", "--name-only", ref, "--" })
  collect({ "git", "ls-files", "--others", "--exclude-standard", "--", "tests", "src/std" })
  table.sort(list_)
  return list_
end

local function duration(seconds)
  local ms = math.floor(seconds * 1000)
  if ms >= 60000 then return ("%dm %02ds"):format(math.floor(ms / 60000), math.floor(ms % 60000 / 1000)) end
  return ("%d.%d s"):format(math.floor(ms / 1000), math.floor(ms % 1000 / 100))
end

-- How a suite runs: the script and the environment its driver adds.
local SCRIPTS = {
  compiler = { "tests/compiler/smoke.sh" },
  tools = { "tests/compiler/tools.sh" },
  run = { "tests/run/run.sh" },
  test = { "tests/test/run.sh" },
  watch = { "tests/watch/run.sh" },
  build = { "tests/build/run.sh", "tests/build/build.sh" },
  project = { "tests/project/run.sh" },
  deps = { "tests/deps/run.sh" },
  luals = { "tests/luals/run.sh" },
  lint = { "tests/lint/run.sh" },
  fmt = { "tests/fmt/run.sh" },
  lsp = { "tests/lsp/run.sh" },
  doc = { "tests/doc/run.sh" },
  repl = { "tests/repl/run.sh" },
  bridge = { "tests/bridge/run.sh" },
  std = { "tests/std/run.sh", vars = { LUNA_TEST_TARGETS = "linux/amd64" } },
  cross = { "tests/std/binaries.sh", vars = { LUNA_TEST_TARGETS = "linux/arm64 linux/rv64" } },
}

-- Runs a suite; its output goes to the log (and to the screen with -v). -> status
local function run_suite(entry, verbose, luna)
  local spec = SCRIPTS[entry.suite]
  local log = assert(fs.open(logs .. "/" .. entry.suite .. ".log", "w"))
  local status = 0
  local scripts = {}
  for _, script in ipairs(spec) do scripts[#scripts + 1] = script end
  for _, script in ipairs(scripts) do
    local cmd = { "sh", script }
    for _, item in ipairs(entry.items) do cmd[#cmd + 1] = item end
    local vars = { LUNA = luna }
    for name, value in pairs(spec.vars or {}) do vars[name] = value end
    local child = assert(process.spawn(cmd, { cwd = root, env = vars, stdout = "pipe", stderr = "stdout" }))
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

local function main(argv)
  local selection = suites.selection()
  local verbose, dry, use_changed, ref = false, false, false, "HEAD"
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
    elseif a == "--changed" then
      use_changed = true
      local nxt = argv[i + 1]
      if nxt and nxt:sub(1, 1) ~= "-" then
        -- a suite name is not a ref
        local suite = nxt:match("^([^:]*)")
        local is_suite = nxt == "quick" or nxt == "all"
        for _, name in ipairs(suites.ALL) do is_suite = is_suite or name == suite end
        if not is_suite then
          ref = nxt
          i = i + 1
        end
      end
    elseif a:sub(1, 1) == "-" then
      die("unknown option " .. a)
    else
      local ok, problem = selection:add(a)
      if not ok then die(problem) end
    end
    i = i + 1
  end
  if use_changed then
    local paths = changed_paths(ref)
    if #paths == 0 then
      print("no changes since " .. ref .. ": nothing to test")
      return 0
    end
    for _, path in ipairs(paths) do
      for _, token in ipairs(suites.affected(path)) do assert(selection:add(token)) end
    end
  end
  local plan = selection:plan()
  if #plan == 0 then
    if use_changed then
      print("the changes affect no suite: nothing to test")
      return 0
    end
    assert(selection:add("quick"))
    plan = selection:plan()
  end

  if dry then
    for _, entry in ipairs(plan) do print(suites.label(entry)) end
    return 0
  end

  local luna = env.get("LUNA") or env.executable()
  assert(fs.mkdir(logs, { parents = true }))
  local summary, failed = {}, 0
  local start_all = time.monotonic()
  for _, entry in ipairs(plan) do
    local label = entry.suite .. (#entry.items > 0 and " (" .. table.concat(entry.items, ",") .. ")" or "")
    print(yellow("✿ " .. label) .. " " .. dim(suites.DESCRIPTIONS[entry.suite]))
    local start = time.monotonic()
    local status = run_suite(entry, verbose, luna)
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

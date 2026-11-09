-- The entry of the program that runs one test file when the project has
-- native modules (luna.cmd.test.native): they are linked into a program, so
-- the file is built into one, as a module of its own. It does what
-- luna.cmd.test.child does and uses only @std, as any program. Arguments:
-- file, report, "1" if the file uses test.only, "1" for --update-snapshots,
-- the --filter pattern ("" for none).
local fs = require("@std.fs")
local test = require("@std.test")

local file, report, only, update, filter = arg[1], arg[2], arg[3] == "1", arg[4] == "1", arg[5]
arg = { [0] = file }
local state = test._state
state.file, state.only, state.update_snapshots = file, only, update
state.filter = filter ~= "" and filter or nil

-- Traceback without the frames of the driver (everything after the xpcall
-- that runs the file).
local function traceback(err)
  local trace = debug.traceback(tostring(err), 2)
  return (trace:gsub("\n%s*%[C%]: in function 'xpcall'.*$", ""))
end

local ok, err = xpcall(function() require("@test.file") end, traceback)
if not ok then test._report(file, false, err) end
test._finish()

local lines = { state.passed, " ", state.failed, " ", state.skipped, " ", state.todo, "\n" }
for _, failure in ipairs(state.failures) do
  lines[#lines + 1] = failure.name .. "\0" .. tostring(failure.message) .. "\0"
end
assert(fs.write(report, table.concat(lines)))
io.stdout:flush()
os.exit(state.failed == 0 and 0 or 1)

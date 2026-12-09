-- One luna at a time changes a project's dependencies (review finding M5).
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local fs = require("@std.fs")
local test = require("@std.test")

-- A test that needs a symbolic link (or a POSIX mode) is skipped on Windows, by name, with the reason.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end
local guard = require("luna.cmd.deps.guard")

local root
test.before_each(function() root = assert(fs.temp_dir()) end)
test.after_each(function() fs.remove(root, { recursive = true }) end)

test("it runs the function holding the lock, and lets go of it, with the results as they were", function()
  local inside
  local a, b, c = guard.run(root, function()
    inside = fs.exists(root .. "/.luna/lock")
    return nil, "message", "code"
  end)
  test.eq({ a, b, c }, { nil, "message", "code" })
  test.eq(inside, true)
end)

test("it is reentrant in one process, and lets go when the function raises", function()
  test.eq(guard.run(root, function() return guard.run(root, function() return "inner" end) end), "inner")
  test.raises(function() guard.run(root, function() error("boom", 0) end) end, "boom")
  test.eq(guard.run(root, function() return "again" end), "again")
end)

-- the lock file is the project's: whatever it holds (review 2, M3), a free lock is taken at once
test("a lock file with any content is no lock: empty, garbage, a pid that is alive", function()
  for _, content in ipairs({ "", "garbage\0\1\2", "1\n", "4194000\n", ("x"):rep(100000) }) do
    assert(fs.write(root .. "/.luna/lock", content, { parents = true }))
    local started = os.time()
    test.eq(guard.run(root, function() return "ok" end), "ok")
    test.ok(os.time() - started <= 1)
  end
end)

posix("a link or a device as the lock is replaced, never read or written through", "no symbolic links or modes there",
  function()
    local target = assert(fs.temp_dir()) .. "/victim"
    assert(fs.write(target, "keep"))
    assert(fs.mkdir(root .. "/.luna", { parents = true }))
    assert(fs.symlink(target, root .. "/.luna/lock"))
    test.eq(guard.run(root, function() return "link" end), "link")
    test.eq(fs.read(target), "keep")
    fs.remove(root .. "/.luna/lock")
    assert(fs.symlink("/dev/zero", root .. "/.luna/lock"))
    test.eq(guard.run(root, function() return "device" end), "device")
    test.eq(fs.lstat(root .. "/.luna/lock").type, "file")
    fs.remove(root .. "/.luna/lock")
    assert(fs.mkdir(root .. "/.luna/lock"))
    test.eq(guard.run(root, function() return "dir" end), "dir")
    fs.remove(target:match("^(.*)/"), { recursive = true })
  end)

-- a lock held by a live luna in another process is waited for, and dies with that process
local function holder(path)
  local script = assert(fs.temp_dir()) .. "/hold.lua"
  assert(fs.write(script, [[
local guard = require("luna.cmd.deps.guard")
guard.run(arg[1], function()
  print("held")
  io.stdout:flush()
  io.read()
end)
]]))
  local process = require("@std.process")
  local child = assert(process.spawn({ require("@std.env").executable(), "run", script, path },
    { stdin = "pipe", stdout = "pipe" }))
  test.eq(child:read(4, 30), "held") -- (a deadline: a child that never says it holds the lock fails the test)
  return child, script
end

test("a lock held by a live process is waited for, then E1212; when it dies the lock is free", function()
  local child, script = holder(root)
  local waited = guard.WAIT
  guard.WAIT = 0.2
  local ok, message, code = guard.run(root, function() return "never" end)
  guard.WAIT = waited
  test.eq({ ok, code }, { nil, "E1212" }, message)
  test.ok(message:find("process %d+"), message)
  child:kill("KILL")
  child:wait()
  test.eq(guard.run(root, function() return "free" end), "free")
  fs.remove(script:match("^(.*)/"), { recursive = true })
end)

test("two waiters never hold it together", function()
  local child, script = holder(root)
  child:write("\n")
  child:wait()
  local inside = 0
  local peak = 0
  for _ = 1, 3 do
    guard.run(root, function()
      inside = inside + 1
      peak = math.max(peak, inside)
      inside = inside - 1
    end)
  end
  test.eq(peak, 1)
  fs.remove(script:match("^(.*)/"), { recursive = true })
end)

posix("a link as .luna is E1211", "no symbolic links there", function()
  local elsewhere = assert(fs.temp_dir())
  assert(fs.symlink(elsewhere, root .. "/.luna"))
  local ok, _, code = guard.run(root, function() return "never" end)
  test.eq({ ok, code }, { nil, "E1211" })
  test.eq(fs.list(elsewhere), {})
  fs.remove(elsewhere, { recursive = true })
end)

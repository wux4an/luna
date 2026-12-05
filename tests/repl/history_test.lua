-- The REPL's history (src/cmd/repl/history.lua): the file in the state directory, 0600, appended entry by
-- entry, the last 1000, multi-line entries as one, an entry that starts with a space not kept.
local fs = require("@std.fs")
local test = require("@std.test")
local history = require("luna.cmd.repl.history")

local function with_dir(fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  local ok, err = pcall(fn, dir)
  local _ = fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

test.describe("where the file is", function()
  test("XDG_STATE_HOME, else ~/.local/state", function()
    test.eq(history.path({ XDG_STATE_HOME = "/s", HOME = "/h" }), "/s/luna/history")
    test.eq(history.path({ HOME = "/h" }), "/h/.local/state/luna/history")
    test.eq(history.path({ XDG_STATE_HOME = "", HOME = "/h" }), "/h/.local/state/luna/history")
  end)

  test("no state directory, no home: no file", function()
    test.eq(history.path({}), nil)
  end)
end)

test.describe("entries", function()
  test("an entry is appended as it is added, and read back by the next session", function()
    with_dir(function(dir)
      local path = dir .. "/state/luna/history"
      local first = history.open({ path = path })
      test.eq(first:entries(), {})
      test.ok(first:add("x = 1"))
      test.ok(first:add("print(x)"))
      test.eq(fs.read(path), "x = 1\nprint(x)\n")
      local second = history.open({ path = path })
      test.eq(second:entries(), { "x = 1", "print(x)" })
    end)
  end)

  test("the file is private to its user", function()
    with_dir(function(dir)
      local path = dir .. "/state/luna/history"
      history.open({ path = path }):add("secret = 1")
      test.eq(assert(fs.stat(path)).mode, "600") -- 0600, as octal digits
    end)
  end)

  test("a multi-line entry is one entry", function()
    with_dir(function(dir)
      local path = dir .. "/h"
      local first = history.open({ path = path })
      first:add("for i = 1, 2 do\n  print(i)\nend")
      first:add([[x = "a\nb" .. '\\']])
      local second = history.open({ path = path })
      test.eq(second:entries(), { "for i = 1, 2 do\n  print(i)\nend", [[x = "a\nb" .. '\\']] })
      test.eq(select(2, fs.read(path):gsub("\n", "")), 2)
    end)
  end)

  test("an entry that starts with a space, or is blank, is not kept", function()
    with_dir(function(dir)
      local h = history.open({ path = dir .. "/h" })
      test.eq(h:add(" secret = 1"), false)
      test.eq(h:add(""), false)
      test.eq(h:add("  \n"), false)
      test.eq(h:entries(), {})
      test.eq(fs.exists(dir .. "/h"), false)
    end)
  end)

  test("the same entry twice in a row is kept once", function()
    with_dir(function(dir)
      local h = history.open({ path = dir .. "/h" })
      test.eq(h:add("a"), true)
      test.eq(h:add("a"), false)
      test.eq(h:add("b"), true)
      test.eq(h:add("a"), true)
      test.eq(h:entries(), { "a", "b", "a" })
    end)
  end)

  test("only the last 1000 entries are read", function()
    with_dir(function(dir)
      local lines = {}
      for i = 1, 1500 do lines[i] = "e" .. i end
      assert(fs.write(dir .. "/h", table.concat(lines, "\n") .. "\n"))
      local h = history.open({ path = dir .. "/h" })
      local entries = h:entries()
      test.eq(#entries, 1000)
      test.eq({ entries[1], entries[1000] }, { "e501", "e1500" })
    end)
  end)

  test("a long file is cut to the limit when it is opened", function()
    with_dir(function(dir)
      local lines = {}
      for i = 1, 2500 do lines[i] = "e" .. i end
      assert(fs.write(dir .. "/h", table.concat(lines, "\n") .. "\n"))
      history.open({ path = dir .. "/h", limit = 1000 })
      local kept = {}
      for line in assert(fs.lines(dir .. "/h")) do kept[#kept + 1] = line end
      test.eq(#kept, 1000)
      test.eq(kept[1], "e1501")
    end)
  end)

  test("two sessions do not erase each other's entries", function()
    with_dir(function(dir)
      local path = dir .. "/h"
      local a, b = history.open({ path = path }), history.open({ path = path })
      a:add("from a 1")
      b:add("from b 1")
      a:add("from a 2")
      test.eq(history.open({ path = path }):entries(), { "from a 1", "from b 1", "from a 2" })
    end)
  end)

  test("a bad line is skipped, and an escape at the end is kept as it is", function()
    with_dir(function(dir)
      assert(fs.write(dir .. "/h", "ok\nlast\\\n"))
      test.eq(history.open({ path = dir .. "/h" }):entries(), { "ok", "last\\" })
    end)
  end)
end)

test.describe("a file that other things have touched", function()
  test("an existing file that others could read is made private when it is opened", function()
    with_dir(function(dir)
      assert(fs.write(dir .. "/h", "old\n", { mode = "644" }))
      test.eq(assert(fs.stat(dir .. "/h")).mode, "644")
      test.eq(history.open({ path = dir .. "/h" }):entries(), { "old" })
      test.eq(assert(fs.stat(dir .. "/h")).mode, "600")
    end)
  end)

  test("an entry over 64 KiB stays in the session and is not written", function()
    with_dir(function(dir)
      local h = history.open({ path = dir .. "/h" })
      local big = "x = '" .. ("a"):rep(70 * 1024) .. "'"
      test.eq(h:add(big), true)
      test.eq(h:add("small = 1"), true)
      test.eq(h:entries(), { big, "small = 1" })
      test.eq(fs.read(dir .. "/h"), "small = 1\n")
    end)
  end)

  test("a line over 64 KiB in the file is skipped when it is read", function()
    with_dir(function(dir)
      assert(fs.write(dir .. "/h", "a\n" .. ("b"):rep(70 * 1024) .. "\nc\n"))
      test.eq(history.open({ path = dir .. "/h" }):entries(), { "a", "c" })
    end)
  end)

  test("a big file is read from its end: the last entries, whatever the file's size", function()
    with_dir(function(dir)
      local lines = {}
      for i = 1, 60000 do lines[i] = "entry " .. i end
      assert(fs.write(dir .. "/h", table.concat(lines, "\n") .. "\n"))
      local entries = history.open({ path = dir .. "/h", limit = 1000 }):entries()
      test.eq({ #entries, entries[1], entries[1000] }, { 1000, "entry 59001", "entry 60000" })
      local kept = 0
      for _ in assert(fs.lines(dir .. "/h")) do kept = kept + 1 end
      test.eq(kept, 1000)
    end)
  end)

  test("long entries that do not fit in the first window are all found", function()
    with_dir(function(dir)
      local lines = {}
      for i = 1, 1200 do lines[i] = "e" .. i .. ("x"):rep(5000) end
      assert(fs.write(dir .. "/h", table.concat(lines, "\n") .. "\n"))
      local entries = history.open({ path = dir .. "/h", limit = 1000 }):entries()
      test.eq(#entries, 1000)
      test.eq({ entries[1]:sub(1, 5), entries[1000]:sub(1, 6) }, { "e201x", "e1200x" })
    end)
  end)

  test("a file of fewer lines than the limit is read whole; a last line without a break is a cut one and is left",
    function()
      with_dir(function(dir)
        assert(fs.write(dir .. "/h", "one\ntwo\nthree"))
        test.eq(history.open({ path = dir .. "/h" }):entries(), { "one", "two" })
      end)
    end)
end)

test.describe("a file that cannot be written", function()
  test("warns once, and keeps the entries of the session in memory", function()
    with_dir(function(dir)
      assert(fs.write(dir .. "/file", "x"))
      local warnings = {}
      local h = history.open({ path = dir .. "/file/history", warn = function(message) warnings[#warnings + 1] = message end })
      test.eq(h:add("a"), true)
      test.eq(h:add("b"), true)
      test.eq(#warnings, 1)
      test.ok(warnings[1]:find(dir .. "/file/history", 1, true), warnings[1])
      test.eq(h:entries(), { "a", "b" })
    end)
  end)

  test("an unreadable file is an empty history, with no warning until something is written", function()
    with_dir(function(dir)
      local warnings = {}
      local h = history.open({ path = dir, warn = function(message) warnings[#warnings + 1] = message end })
      test.eq(h:entries(), {})
      test.eq(#warnings, 0)
    end)
  end)

  test("without a path (no HOME) history lives in memory", function()
    local h = history.open({ path = nil })
    test.eq(h:add("a"), true)
    test.eq(h:entries(), { "a" })
  end)
end)

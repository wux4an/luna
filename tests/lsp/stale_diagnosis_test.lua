-- A change LuaLS never diagnosed (internals/specs/luals.md, decision 18): a diagnosis that its own empty list made
-- uncancellable went on after a newer change and, ending with nothing to say, closed that change's diagnosis. Seen
-- on the macOS runners, where the older checks outlast the round trip of the next change. lib/stale_diagnosis.lua
-- runs the sequence inside the installed LuaLS with its timers held, so the order is the same on every machine.
local fs = require("@std.fs")
local test = require("@std.test")
local client = require("client")
local luals = require("luna.cmd.lib.luals")

local HOME = assert(luals.home())
local HARNESS = assert(fs.realpath("tests/lsp/lib/stale_diagnosis.lua"))

-- What the harness says (`diagnosed`, `lost` or `missed` about the third version; with `scenario` `open`, how many
-- diagnoses an opening ran), `mode` being `fix` or `nofix`.
local function run(mode, scenario)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  local ok, result = pcall(function()
    assert(fs.write(dir .. "/src/main.lua", "print(1)\n", { parents = true }))
    return assert(luals.run_script(HARNESS, { HOME, dir, mode, scenario }))
  end)
  fs.remove(dir, { recursive = true })
  if not ok then error(result, 0) end
  test.eq(result.code, 0, result.stderr)
  return (result.stdout:gsub("%s+$", ""))
end

test("LuaLS alone loses the change: the sequence reaches the race", function()
  -- (if a new LuaLS diagnoses it, the race is gone there: fixes.lua's stale_diagnosis can go with it)
  test.eq(run("nofix"), "lost")
end)

test("with luna's fix, every change is diagnosed", function()
  test.eq(run("fix"), "diagnosed")
end)

test("an opened document is diagnosed as often with the fix as without", function()
  -- (LuaLS: one diagnosis for the opening, one for the change of its text; a `clear` that closed nothing would make 3)
  test.eq({ run("nofix", "open"), run("fix", "open") }, { "2", "2" })
end)

test("luna lsp's LuaLS has the fix, applied by luna's plugin", function()
  client.project({ ["Luna.toml"] = '[package]\nname = "app"\nversion = "0.1.0"\n', ["main.lua"] = "local a = 1\n" },
    function(dir)
      local cache = assert(fs.realpath(assert(fs.temp_dir())))
      local c = client.start(dir, cache)
      local ok, err = pcall(function()
        c:initialize()
        c:diagnostics(c:open("main.lua"))
        -- (LuaLS's logs whole: the plugin is loaded long before their ends)
        local log = ""
        for _, run in ipairs(fs.list(cache .. "/luals") or {}) do
          for _, file in ipairs(fs.list(cache .. "/luals/" .. run) or {}) do
            if file:find("%.log$") then log = log .. (fs.read(cache .. "/luals/" .. run .. "/" .. file) or "") end
          end
        end
        local _, times = log:gsub("luna: fix stale_diagnosis applied", "")
        test.eq(times, 1, log:sub(-2000))
        test.eq(c:stop(), 0)
      end)
      if c.child:running() then
        c.child:kill("KILL")
        c.child:wait()
      end
      fs.remove(cache, { recursive = true })
      if not ok then error(err, 0) end
    end)
end)

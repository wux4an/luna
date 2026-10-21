-- luna.cmd.lint.levels: a lint's level from its group, Luna.toml and flags.
local test = require("@std.test")
local levels = require("luna.cmd.lint.levels")

test("the groups' defaults, with a lint's own", function()
  local l = levels.resolve()
  test.eq({ l["undefined-global"], l["need-check-nil"], l["unused-local"], l["no-unknown"], l["trailing-space"] },
    { "deny", "warn", "warn", "allow", "allow" })
end)

test("Luna.toml: a lint by code or name beats its group", function()
  local l = levels.resolve({ style = "allow", L3005 = "deny", ["empty-block"] = "warn", pedantic = "warn" })
  test.eq({ l["unused-local"], l["redefined-local"], l["empty-block"], l["no-unknown"] },
    { "allow", "deny", "warn", "warn" })
end)

test("flags after Luna.toml; -D warnings turns warnings into errors", function()
  local l = levels.resolve({ style = "allow" }, { warn = { "style" }, allow = { "L3001" } })
  test.eq({ l["unused-local"], l["empty-block"] }, { "allow", "warn" })
  l = levels.resolve(nil, { deny = { "warnings" } })
  test.eq({ l["need-check-nil"], l["no-unknown"], l["undefined-global"] }, { "deny", "allow", "deny" })
end)

test("an unknown key on the command line", function()
  test.eq(levels.unknown({ warn = { "style", "unused-locals" } }), "unused-locals")
  test.eq(levels.unknown({ deny = { "warnings", "L1001" } }), nil)
end)

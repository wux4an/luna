-- What a dependency makes luna print goes through one sanitizer (internals/specs/dependencies.md, D23):
-- a terminal never obeys a control, a C1 control or a reordering mark that came from a package.
local test = require("@std.test")
local permissions = require("luna.cmd.build.permissions")

local HOSTILE = "a\27[2K\r\127b\194\155c\226\128\174d\226\129\166e\n\tf\255"

local function clean(text)
  return not text:find("[%z\1-\8\11-\31\127]") and not text:find("\194[\128-\159]") and
    not text:find("\226\128[\142\143\170-\174]")
    and not text:find("\226\129[\166-\169]") and not text:find("\255")
end

test.describe("permissions.line and permissions.text", function()
  test("line writes controls, DEL, C1, bidi marks and bad UTF-8 as \\xNN, on one line", function()
    local out = permissions.line(HOSTILE)
    test.ok(clean(out), out)
    test.ok(not out:find("\n", 1, true), "one line")
    test.ok(out:find("\\x1b", 1, true) and out:find("\\x0a", 1, true), out)
    test.eq(permissions.line("plain ü text"), "plain ü text")
    test.eq(permissions.line('say "hi" \\'), 'say "hi" \\', "quotes are not touched")
  end)

  test("text keeps newlines and tabs and escapes the rest", function()
    local out = permissions.text(HOSTILE)
    test.ok(out:find("e\n\tf", 1, true), out)
    test.ok(not out:find("\27", 1, true) and not out:find("\r", 1, true) and not out:find("\194\155", 1, true), out)
    test.ok(not out:find("\226\128\174", 1, true), out)
  end)

  test("show still quotes", function()
    test.eq(permissions.show('a"b'), 'a\\"b')
    test.ok(clean(permissions.show(HOSTILE)))
  end)
end)

-- A checker whose terminal is a pair of in-memory streams.
local function checker(answers, extra)
  local shown = {}
  local request = {
    grants = permissions.grants({}, extra or {}),
    script = "evil\27[31m 1.0",
    label = "evil\27[31m 1.0",
    dependency = true,
    interactive = true,
    stdin = { read = function() return table.remove(answers, 1) end },
    stderr = { write = function(_, ...) shown[#shown + 1] = table.concat({ ... }) end, flush = function() end },
  }
  return permissions.new(request, function() return "the dependency's\27[0m build" end), shown
end

test.describe("the prompt", function()
  test("everything a dependency says is sanitized: label, api, where", function()
    local check, shown = checker({ "n" })
    local ok, message = check.check("run", "make", "command build: sh -c \"x\27[2K\r\226\128\174 ALLOW\"")
    test.eq(ok, nil)
    local text = table.concat(shown)
    test.ok(clean(text), text)
    test.ok(text:find("ALLOW", 1, true) and text:find("\\x1b", 1, true), text)
    test.ok(clean(message), message)
  end)

  test("a decision is per program and the grant by flag covers it without a prompt", function()
    local check, shown = checker({}, { allow_run = "make" })
    test.eq(check.check("run", "make", "x"), true)
    test.eq(#shown, 0)
  end)
end)

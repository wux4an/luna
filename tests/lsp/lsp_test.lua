-- luna lsp (internals/specs/luna-lsp.md), driven by an LSP client of our own
-- (lib/client.lua) with a deadline on every wait.
local fs = require("@std.fs")
local test = require("@std.test")

-- Windows has no symbolic links, FIFOs or POSIX modes in @std.fs (internals/specs/release-pipeline.md, phase 5b, stage 3):
-- a test that needs one is skipped there, with the reason in its name.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end
local client = require("client")

-- Runs fn(c, dir, cache) with a server started on a project of `files`,
-- initialized, and a cache of its own; the server is stopped afterwards if
-- fn left it running.
local function with_server(files, fn)
  client.project(files, function(dir)
    local cache = assert(fs.realpath(assert(fs.temp_dir())))
    local c = client.start(dir, cache)
    local ok, err = pcall(fn, c, dir, cache)
    if c.child:running() then
      c.child:kill("KILL")
      c.child:wait()
    end
    fs.remove(cache, { recursive = true })
    if not ok then error(err, 0) end
  end)
end

local HELLO = {
  ["main.lua"] = 'local fs = require("@std.fs")\nlocal text = fs.read("x")\nprint(text)\n',
}

test("initialize answers with LuaLS's capabilities", function()
  with_server(HELLO, function(c)
    local response = c:initialize()
    test.ok(response.result and response.result.capabilities.hoverProvider)
    test.eq(c:stop(), 0)
  end)
end)

test("hover on an @std function shows its documentation", function()
  with_server(HELLO, function(c)
    c:initialize()
    local uri = c:open("main.lua")
    local response = c:ask("textDocument/hover", uri, 1, 17)
    local value = response.result and response.result.contents and response.result.contents.value or ""
    test.ok(value:find("function std.fs.read(path: string)", 1, true) and value:find("Reads a whole file", 1, true),
      value)
    test.eq(c:stop(), 0)
  end)
end)

test("the server's requests reach the editor and their answers come back", function()
  with_server(HELLO, function(c)
    c:initialize()
    local uri = c:open("main.lua")
    -- Answered by then: LuaLS asks for the editor's configuration first.
    c:request("textDocument/hover", { textDocument = { uri = uri }, position = { line = 1, character = 17 } })
    test.ok(#c.server_requests > 0)
    test.eq(c:stop(), 0)
  end)
end)

test("shutdown and exit end the server with 0, and LuaLS with it", function()
  with_server(HELLO, function(c, _, cache)
    c:initialize()
    test.ok(#client.processes(cache) > 0)
    test.eq(c:stop(), 0)
    test.eq(client.processes(cache), {})
    test.eq(fs.list(cache .. "/luals") and #fs.list(cache .. "/luals") or 0, 1) -- only meta-<version>
  end)
end)

test("exit without shutdown, or stdin closed, ends it with 1", function()
  with_server(HELLO, function(c, _, cache)
    c:initialize()
    c:notify("exit")
    test.eq(c:finish(), 1)
    test.eq(client.processes(cache), {})
  end)
  with_server(HELLO, function(c, _, cache)
    c:initialize()
    c.child:close_stdin()
    test.eq(c:finish(), 1)
    test.eq(client.processes(cache), {})
  end)
end)

-- A server that dies at its start, with code 0 and nothing said, made the first write of a test fail on Windows
-- (internals/specs/release-pipeline.md, phase 5b, stage 5): many starts in a row, each written to and ended by its
-- input's end, which a server that is not there anymore cannot do.
test("starts: a server alive at its first write ends with 1 when its input ends", function()
  client.project({ ["Luna.toml"] = '[package]\nname = "app"\nversion = "0.1.0"\n' }, function(dir)
    local cache = assert(fs.realpath(assert(fs.temp_dir())))
    for _ = 1, 40 do
      local c = client.start(dir, cache)
      c:send({ method = "$/ping" })
      c.child:close_stdin()
      test.eq(c:finish(), 1)
    end
    fs.remove(cache, { recursive = true })
  end)
end)

-- LuaLS on Windows (bee.lua) found its threads' channels through a file with the same name in the temporary directory, so
-- servers that started together read each other's port: "Duplicate channel", or a wait for ever
-- (internals/specs/luals.md, decision on Windows' temporary directories).
test("together: servers started at the same moment all answer and all end with 0", function()
  client.project(HELLO, function(dir)
    for _ = 1, 3 do
      local cache = assert(fs.realpath(assert(fs.temp_dir())))
      local clients, ids = {}, {}
      for i = 1, 4 do
        clients[i] = client.start(dir, cache)
        ids[i] = clients[i]:start_initialize()
      end
      local failure
      for i, c in ipairs(clients) do
        local ok, err = pcall(function()
          c:finish_initialize(ids[i], 30)
          test.eq(c:stop(20), 0)
        end)
        if not ok and not failure then failure = err end
        if c.child:running() then
          c.child:kill("KILL")
          c.child:wait()
        end
      end
      fs.remove(cache, { recursive = true })
      if failure then error(failure, 0) end
    end
  end)
end)

test("cycles: a server started, initialized and stopped again and again always ends with 0", function()
  for _ = 1, 6 do
    with_server(HELLO, function(c)
      -- (a server that does not answer is stopped, to say what it had written)
      local ok, err = pcall(function()
        c:initialize(20)
        test.eq(c:stop(20), 0)
      end)
      if not ok then
        c.child:kill("KILL")
        local result = c.child:wait(5)
        error(("%s; its stderr: %q"):format(tostring(err), result and result.stderr or "?"), 0)
      end
    end)
  end
end)

-- A project of several files: modules found as `luna run` finds them, from
-- the entry's directory (src/) and its lib/, and @std by both names.
local PROJECT = {
  ["Luna.toml"] = '[package]\nname = "app"\nversion = "0.1.0"\n',
  ["src/main.lua"] = table.concat({
    'local greet = require("greet")',
    'local util = require("util")',
    'local fs = require("std.fs")',
    'print(greet.hello(util.name()), fs.is_file("x"))',
    "local unused = 1",
    "",
  }, "\n"),
  ["src/greet.lua"] =
  'local M = {}\n\n---@param name string\n---@return string\nfunction M.hello(name) return "hi " .. name end\n\nreturn M\n',
  ["src/lib/util.lua"] = 'local M = {}\n\n---@return string\nfunction M.name() return "x" end\n\nreturn M\n',
}

-- Every file under `dir`, for a check that nothing was written there.
local function listing(dir)
  local list = {}
  for entry in fs.walk(dir) do list[#list + 1] = entry.path:sub(#dir + 2) .. ":" .. entry.type end
  table.sort(list)
  return list
end

test("a project's modules: definitions across files, from src/ and src/lib/", function()
  with_server(PROJECT, function(c, dir)
    c:initialize()
    local uri = c:open("src/main.lua")
    local hello = c:ask("textDocument/definition", uri, 3, 13)
    test.ok(hello.result and hello.result[1] and hello.result[1].uri == client.uri(dir .. "/src/greet.lua"),
      require("@std.json").encode(hello))
    local name = c:ask("textDocument/definition", uri, 3, 24)
    test.ok(name.result and name.result[1] and name.result[1].uri == client.uri(dir .. "/src/lib/util.lua"),
      require("@std.json").encode(name))
    test.eq(c:stop(), 0)
  end)
end)

test("required modules and std.x are known: no undefined names", function()
  with_server(PROJECT, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    -- The unused local: LuaLS publishes nothing for a file without problems.
    local list = c:diagnostics(uri, function(l) return #l > 0 end)
    for _, d in ipairs(list) do
      test.ok(not tostring(d.message):find("undefined", 1, true) and not tostring(d.code):find("undefined", 1, true),
        require("@std.json").encode(d))
    end
    -- luna's plugin needs no trust from the editor.
    for _, method in ipairs(c.server_requests) do test.ok(method ~= "window/showMessageRequest") end
    local hover = c:ask("textDocument/hover", uri, 3, 36)
    test.ok(require("@std.json").encode(hover.result or {}):find("std.fs.is_file", 1, true),
      require("@std.json").encode(hover))
    test.eq(c:stop(), 0)
  end)
end)

test("range and on-type formatting are not offered; nothing is written in the project", function()
  with_server(PROJECT, function(c, dir)
    local before = listing(dir)
    local response = c:initialize()
    local caps = response.result.capabilities
    test.eq(caps.documentRangeFormattingProvider, nil)
    test.eq(caps.documentOnTypeFormattingProvider, nil)
    c:open("src/main.lua")
    c:ask("textDocument/hover", client.uri(dir .. "/src/main.lua"), 0, 8)
    test.eq(c:stop(), 0)
    test.eq(listing(dir), before)
  end)
end)

-- The first diagnostic with `code`, or nil.
local function find(list, code)
  for _, d in ipairs(list) do
    if d.code == code then return d end
  end
  return nil
end

local function has(code)
  return function(list) return find(list, code) ~= nil end
end

local LINTED = {
  ["Luna.toml"] = '[package]\nname = "app"\nversion = "0.1.0"\n',
  ["src/main.lua"] = 'local unused = 1\nprint(undefined_name)\nlocal fs = require("std.fs")\nprint(fs)\n',
}

test("diagnostics carry luna's codes, its source and severities by level", function()
  with_server(LINTED, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    local list = c:diagnostics(uri, function(l) return find(l, "L3001") and find(l, "L1001") and find(l, "L3050") end)
    test.eq({ find(list, "L3001").severity, find(list, "L3001").source }, { 2, "luna" }) -- style: warn
    test.eq(find(list, "L1001").severity, 1) -- correctness: deny
    test.eq(find(list, "L3050").severity, 2) -- luna's std-alias
    for _, d in ipairs(list) do test.ok(d.code:match("^L%d%d%d%d$"), d.code) end
    test.eq(c:stop(), 0)
  end)
end)

test("[lint.levels]: allow drops a lint, deny makes it an error", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"] .. '\n[lint.levels]\nunused-local = "allow"\nstd-alias = "deny"\n',
    ["src/main.lua"] = LINTED["src/main.lua"],
  }
  with_server(files, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    local list = c:diagnostics(uri, function(l) return find(l, "L1001") and find(l, "L3050") end)
    test.eq(find(list, "L3001"), nil)
    test.eq(find(list, "L3050").severity, 1)
    test.eq(c:stop(), 0)
  end)
end)

test("a parse error is L1000; diagnostics follow the text as it changes", function()
  with_server(LINTED, function(c)
    c:initialize()
    local uri = c:open("src/main.lua", "local = 1\n")
    c:diagnostics(uri, has("L1000"))
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 2 }, contentChanges = { { text = "local fixed = 1\nprint(fixed)\n" } },
    })
    c:diagnostics(uri, function(l) return #l == 0 end)
    test.ok(c.last_diagnostics_body:find('"diagnostics":[]', 1, true), c.last_diagnostics_body) -- an array
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 3 }, contentChanges = { { text = "local again = 1\n" } },
    })
    c:diagnostics(uri, has("L3001"))
    test.eq(c:stop(), 0)
  end)
end)

-- The same sequence on servers made again and again: a LuaLS that sometimes publishes nothing for the last change
-- (seen on macOS runners) shows itself within a few cycles, with the end of LuaLS's log in the failure.
test("changes: every change of a document is diagnosed, on servers started again and again", function()
  for _ = 1, 6 do
    with_server(LINTED, function(c)
      c:initialize()
      local uri = c:open("src/main.lua", "local = 1\n")
      c:diagnostics(uri, has("L1000"))
      c:notify("textDocument/didChange", {
        textDocument = { uri = uri, version = 2 }, contentChanges = { { text = "local fixed = 1\nprint(fixed)\n" } },
      })
      c:diagnostics(uri, function(l) return #l == 0 end)
      c:notify("textDocument/didChange", {
        textDocument = { uri = uri, version = 3 }, contentChanges = { { text = "local again = 1\n" } },
      })
      c:diagnostics(uri, has("L3001"))
      test.eq(c:stop(), 0)
    end)
  end
end)

test("files under [lint].exclude get no diagnostics", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"] .. '\n[lint]\nexclude = ["src/gen"]\n',
    ["src/main.lua"] = "local unused = 1\n",
    ["src/gen/made.lua"] = "local unused = 1\n",
  }
  with_server(files, function(c)
    c:initialize()
    local made = c:open("src/gen/made.lua")
    local main = c:open("src/main.lua")
    c:diagnostics(main, has("L3001"))
    -- Published for made.lua by then, if at all: always empty.
    for _, m in ipairs(c.seen_diagnostics[made] or {}) do test.eq(m, {}) end
    test.eq(c:stop(), 0)
  end)
end)

test("a change of Luna.toml while running: new levels, without a restart", function()
  with_server(LINTED, function(c, dir)
    c:initialize()
    local uri = c:open("src/main.lua")
    test.eq(find(c:diagnostics(uri, has("L3001")), "L3001").severity, 2)
    assert(fs.write(dir .. "/Luna.toml", LINTED["Luna.toml"] .. '\n[lint.levels]\nunused-local = "deny"\n'))
    c:diagnostics(uri, function(l) return find(l, "L3001") and find(l, "L3001").severity == 1 end)
    assert(fs.write(dir .. "/Luna.toml", LINTED["Luna.toml"] .. '\n[lint.levels]\nunused-local = "allow"\n'))
    c:diagnostics(uri, function(l) return find(l, "L1001") and not find(l, "L3001") end)
    test.eq(c:stop(), 0)
  end)
end)

test("a Luna.toml that does not load is reported once; the last good one stays", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"] .. '\n[lint.levels]\nunused-local = "deny"\n',
    ["src/main.lua"] = LINTED["src/main.lua"],
  }
  with_server(files, function(c, dir)
    c:initialize()
    local uri = c:open("src/main.lua")
    c:diagnostics(uri, function(l) return find(l, "L3001") and find(l, "L3001").severity == 1 end)
    assert(fs.write(dir .. "/Luna.toml", "[package\n"))
    local shown = c:wait(function(m) return m.method == "window/showMessage" end, 30, "a message")
    test.ok(shown.params.message:find("Luna.toml", 1, true), shown.params.message)
    test.eq(shown.params.type, 1)
    -- Saved again, still broken: not reported a second time.
    assert(fs.write(dir .. "/Luna.toml", "[package\n\n"))
    local again = pcall(c.wait, c, function(m) return m.method == "window/showMessage" end, 2)
    test.eq(again, false)
    -- The levels are still the good file's.
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 2 }, contentChanges = { { text = "local other = 1\n" } },
    })
    c:diagnostics(uri, function(l) return find(l, "L3001") and find(l, "L3001").severity == 1 end)
    test.eq(c:stop(), 0)
  end)
end)

test("a change of the entry in Luna.toml changes where modules are found", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"],
    ["src/main.lua"] = 'local m = require("helper")\nprint(m.value)\n',
    ["app/helper.lua"] = "return { value = 1 }\n",
  }
  with_server(files, function(c, dir)
    c:initialize()
    local uri = c:open("src/main.lua")
    c:ask("textDocument/hover", uri, 1, 1) -- the workspace is loaded
    local function definition()
      local r = c:request("textDocument/definition",
        { textDocument = { uri = uri }, position = { line = 1, character = 9 } })
      return require("@std.json").encode(r.result or {})
    end
    test.eq(definition():find("app/helper.lua", 1, true), nil)
    assert(fs.write(dir .. "/Luna.toml", LINTED["Luna.toml"] .. '\n[build]\nentry = "app/main.lua"\n'))
    local deadline = require("@std.time").monotonic() + 30
    local found
    repeat
      require("@std.time").sleep(0.5)
      found = definition():find("app/helper.lua", 1, true)
    until found or require("@std.time").monotonic() > deadline
    test.ok(found, "helper.lua found from app/ after the change")
    test.eq(c:stop(), 0)
  end)
end)

-- `text` as `luna fmt -` formats it in `dir` (its project's style).
local function luna_fmt(dir, text)
  local r = assert(require("@std.process").run({ client.LUNA, "fmt", "-" }, {
    cwd = dir, stdin = text, clear_env = true, env = { LUNA_CACHE_DIR = dir .. "/.cache" },
  }))
  return r.stdout
end

-- The editor's formatting of `uri`: its response.
local function formatting(c, uri)
  return c:request("textDocument/formatting", {
    textDocument = { uri = uri }, options = { tabSize = 8, insertSpaces = false },
  })
end

local UGLY = 'local b = require("b")\nlocal a = require("a")\nlocal  x={1,2}\nif x then print( a,b ) end\n'

test("formatting gives what luna fmt - gives: one edit of the whole document", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["src/main.lua"] = UGLY }, function(c, dir)
    c:initialize()
    local uri = c:open("src/main.lua")
    local response = formatting(c, uri)
    test.eq(#response.result, 1)
    local edit = response.result[1]
    test.eq(edit.range.start, { line = 0, character = 0 })
    test.eq(edit.range["end"], { line = 4, character = 0 })
    test.eq(edit.newText, luna_fmt(dir, UGLY))
    test.ok(edit.newText:find('local a = require("a")\nlocal b = require("b")', 1, true), edit.newText) -- sorted
    test.eq(c:stop(), 0)
  end)
end)

test("formatting follows [fmt] and ignores the editor's options; unchanged text gives no edits", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"] .. '\n[fmt]\nquote_style = "single"\nindent_size = 4\n',
    ["src/main.lua"] = 'if x then\nprint("hi")\nend\n',
  }
  with_server(files, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    local text = formatting(c, uri).result[1].newText
    test.eq(text, "if x then\n    print('hi')\nend\n")
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 2 }, contentChanges = { { text = text } },
    })
    local again = formatting(c, uri)
    test.eq(again.result, {})
    test.eq(c:stop(), 0)
  end)
end)

test("formatting follows incremental changes of the document", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["src/main.lua"] = 'local s = "é😀"\n' }, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 2 },
      contentChanges = { {
        range = { start = { line = 0, character = 15 }, ["end"] = { line = 0, character = 15 } },
        text = "\nlocal  t=s",
      } },
    })
    local edits = formatting(c, uri).result
    test.eq(edits[1].newText, 'local s = "é😀"\nlocal t = s\n')
    test.eq(c:stop(), 0)
  end)
end)

test("a document that does not parse is not formatted: E0901", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["src/main.lua"] = "local = 1\n" }, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    local response = formatting(c, uri)
    test.eq(response.result, nil)
    test.eq(response.error.data.code, "E0901")
    test.ok(response.error.message:find("does not parse", 1, true), response.error.message)
    test.eq(c:stop(), 0)
  end)
end)

test("files under [fmt].exclude are not formatted", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"] .. '\n[fmt]\nexclude = ["src/gen"]\n',
    ["src/gen/made.lua"] = UGLY,
  }
  with_server(files, function(c)
    c:initialize()
    local uri = c:open("src/gen/made.lua")
    test.eq(formatting(c, uri).result, {})
    test.eq(c:stop(), 0)
  end)
end)

test("codestyle-check, when its level is not allow: L6007 where luna fmt would change, gone once formatted", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"] .. '\n[lint.levels]\ncodestyle-check = "warn"\n',
    ["src/main.lua"] = 'print("ok")\nlocal  x=1\nprint(x)\n',
  }
  with_server(files, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    local d = find(c:diagnostics(uri, has("L6007")), "L6007")
    test.eq({ d.range.start.line, d.severity, d.source }, { 1, 2, "luna" })
    local edits = formatting(c, uri).result
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 2 }, contentChanges = { { text = edits[1].newText } },
    })
    c:diagnostics(uri, function(l) return not find(l, "L6007") end)
    test.eq(c:stop(), 0)
  end)
end)

test("codestyle-check at allow (its default): luna fmt never runs for it", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["src/main.lua"] = "local  x=1\nprint(x)\n" }, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    c:ask("textDocument/hover", uri, 1, 6)
    local seen = false
    for _, list in ipairs(c.seen_diagnostics[uri] or {}) do
      if find(list, "L6007") then seen = true end
    end
    test.eq(seen, false)
    test.eq(c:stop(), 0)
  end)
end)

test("codestyle-check turned on in Luna.toml while a file is open: checked at once", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["src/main.lua"] = "local  x=1\nprint(x)\n" }, function(c, dir)
    c:initialize()
    local uri = c:open("src/main.lua")
    c:ask("textDocument/hover", uri, 1, 6)
    assert(fs.write(dir .. "/Luna.toml", LINTED["Luna.toml"] .. '\n[lint.levels]\ncodestyle-check = "deny"\n'))
    local d = find(c:diagnostics(uri, has("L6007")), "L6007")
    test.eq({ d.range.start.line, d.severity }, { 0, 1 })
    test.eq(c:stop(), 0)
  end)
end)

-- The code actions for diagnostic `d` of `uri`.
local function actions(c, uri, d)
  local response = c:request("textDocument/codeAction", {
    textDocument = { uri = uri }, range = d.range, context = { diagnostics = { d } },
  })
  return response.result or {}
end

-- `text` with an action's edits of `uri` applied (from the end, as they
-- do not overlap); positions are in bytes for ASCII text.
local function apply(text, edits)
  local lines = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  table.sort(edits, function(a, b)
    if a.range.start.line ~= b.range.start.line then return a.range.start.line > b.range.start.line end
    return a.range.start.character > b.range.start.character
  end)
  local function offset(p)
    local at = 1
    for i = 1, p.line do at = at + #lines[i] + 1 end
    return at + p.character
  end
  for _, e in ipairs(edits) do
    text = text:sub(1, offset(e.range.start) - 1) .. e.newText .. text:sub(offset(e.range["end"]))
  end
  return text
end

test("LuaLS's code actions work on luna's codes: disable a lint on a line", function()
  with_server(LINTED, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    local d = find(c:diagnostics(uri, has("L3001")), "L3001")
    local found
    for _, a in ipairs(actions(c, uri, d)) do
      local text = require("@std.json").encode(a.edit or {})
      if text:find("disable-next-line: unused-local", 1, true) then found = a end
    end
    test.ok(found, "an action that disables unused-local")
    for _, ad in ipairs(found.diagnostics or {}) do test.ok(ad.code:match("^L%d+$"), ad.code) end
    test.eq(c:stop(), 0)
  end)
end)

test("a luna lint's fix is a quick fix: what luna lint --fix writes", function()
  local text = 'local fs = require("std.fs")\nprint(fs)\n'
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["src/main.lua"] = text }, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    local d = find(c:diagnostics(uri, has("L3050")), "L3050")
    local fix
    for _, a in ipairs(actions(c, uri, d)) do
      if a.kind == "quickfix" and a.title:find("luna", 1, true) then fix = a end
    end
    test.ok(fix, "luna's quick fix")
    test.eq(apply(text, fix.edit.changes[uri]), 'local fs = require("@std.fs")\nprint(fs)\n')
    test.eq(c:stop(), 0)
  end)
end)

test("an annotation luna doc infers is a quick fix: the line written above the function", function()
  local text =
  'local m = {}\n\n--- Greets.\nfunction m.greet(name)\n  return "Hello, " .. tostring(name)\nend\n\nreturn m\n'
  local toml = LINTED["Luna.toml"] .. '\n[lint.levels]\nmissing-return-doc = "warn"\n'
  with_server({ ["Luna.toml"] = toml, ["src/m.lua"] = text }, function(c)
    c:initialize()
    local uri = c:open("src/m.lua")
    local d = find(c:diagnostics(uri, has("L8052")), "L8052")
    local fix
    for _, a in ipairs(actions(c, uri, d)) do
      if a.kind == "quickfix" and a.title:find("luna", 1, true) then fix = a end
    end
    test.ok(fix, "luna's quick fix")
    test.eq(apply(text, fix.edit.changes[uri]),
      'local m = {}\n\n--- Greets.\n---@return string\nfunction m.greet(name)\n  return "Hello, " .. tostring(name)\nend\n\nreturn m\n')
    test.eq(c:stop(), 0)
  end)
end)

-- Templates (.lt): LuaLS sees the chunk @std.template compiles them to, as
-- edits of the template, so positions inside tags are the template's own.
local PAGE = table.concat({
  "<%",
  "---@param user {name: string}",
  "---@helper money fun(n: number): string",
  "%>",
  "<p><%= user.nmae %></p>",
  "<p><%= missing %> <%= money(1) %></p>",
  "",
}, "\n")

test("a template: an undefined field and name on their own lines and columns", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = PAGE }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    local list = c:diagnostics(uri, function(l) return find(l, "L1002") and find(l, "L1001") end)
    test.eq(find(list, "L1002").range.start, { line = 4, character = 12 })
    test.eq(find(list, "L1002").range["end"], { line = 4, character = 16 })
    test.eq(find(list, "L1001").range.start, { line = 5, character = 7 })
    -- Nothing about the generated code or the HTML.
    for _, d in ipairs(list) do test.ok(d.code == "L1001" or d.code == "L1002", require("@std.json").encode(d)) end
    test.eq(c:stop(), 0)
  end)
end)

test("a template: hover on a declared helper and on an input shows their types", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = PAGE }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    local helper = require("@std.json").encode(c:ask("textDocument/hover", uri, 5, 24).result)
    test.ok(helper:find("local money: fun(n: number)", 1, true), helper)
    local input = require("@std.json").encode(c:ask("textDocument/hover", uri, 4, 8).result)
    test.ok(input:find("name: string", 1, true), input)
    test.eq(c:stop(), 0)
  end)
end)

test("a template that does not translate: LuaLS says nothing about its HTML", function()
  local broken = "<p>Hello <%= name\n<div class='x'>\n"
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/broken.lt"] = broken, ["src/main.lua"] = "local u = 1\n" },
    function(c)
      c:initialize()
      local uri = c:open("views/broken.lt", nil, "lua-template")
      local main = c:open("src/main.lua")
      c:diagnostics(main, has("L3001")) -- LuaLS has diagnosed by then
      c:request("textDocument/hover", { textDocument = { uri = uri }, position = { line = 0, character = 1 } })
      -- Only luna's own error (E0114), nothing of LuaLS's.
      for _, list in ipairs(c.seen_diagnostics[uri] or {}) do
        for _, d in ipairs(list) do test.eq(d.code, "E0114") end
      end
      test.eq(c:stop(), 0)
    end)
end)

test("the translator gives the same chunk in LuaLS (Lua 5.5) as in luna (5.1)", function()
  local luals = require("luna.cmd.lib.luals")
  local template = require("@std.template")
  local home = assert(luals.home())
  local sources = { PAGE, "a <%% b <%- c -%>\nd\r\n<%# x\ny %>\0\127\"\\", "<% for i = 1, 3 do %><%= i %><% end %>" }
  client.project({}, function(dir)
    local script = dir .. "/chunks.lua"
    assert(fs.write(script, ([[
      local translate = dofile(%q)
      local sources = { ... }
      for i = 1, #sources do
        local f = assert(io.open(sources[i], "rb"))
        local chunk = assert(translate.chunk(f:read("a"), "t"))
        f:close()
        io.write(#chunk.code, "\n", chunk.code)
      end
    ]]):format(home .. "/luna/library/@std/template/internal/translate.lua")))
    local files, expected = {}, {}
    for i, source in ipairs(sources) do
      files[i] = dir .. "/" .. i .. ".lt"
      assert(fs.write(files[i], source))
      local code = assert(template.to_lua(source, { name = "t" }))
      expected[#expected + 1] = #code .. "\n" .. code
    end
    local result = assert(luals.run_script(script, files))
    -- (LuaLS writes lines with CRLF to a pipe on Windows)
    test.eq((result.stdout:gsub("\r\n", "\n")), table.concat(expected), result.stderr)
  end)
end)

test("a template's own error (E0114) as it is typed, gone once fixed", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = "<p><%= name %></p>\n" }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 2 }, contentChanges = { { text = "<p>\n<%= name </p>\n" } },
    })
    local d = find(c:diagnostics(uri, has("E0114")), "E0114")
    test.eq({ d.range.start.line, d.severity, d.source }, { 1, 1, "luna" })
    test.ok(d.message:find("unclosed <%=", 1, true), d.message)
    c:notify("textDocument/didChange", {
      textDocument = { uri = uri, version = 3 }, contentChanges = { { text = "<p>\n<%= name %></p>\n" } },
    })
    c:diagnostics(uri, function(l) return not find(l, "E0114") end)
    test.eq(c:stop(), 0)
  end)
end)

test("a template: requests outside its code get nothing, inside they reach LuaLS; no semantic tokens", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = PAGE }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    local inside = c:ask("textDocument/hover", uri, 4, 8)
    test.ok(type(inside.result) == "table" and inside.result.contents, require("@std.json").encode(inside))
    local outside = c:request("textDocument/hover",
      { textDocument = { uri = uri }, position = { line = 4, character = 1 } })
    local null = require("@std.json").null
    test.eq(outside.result, null)
    local completion = c:request("textDocument/completion", {
      textDocument = { uri = uri }, position = { line = 4, character = 20 },
    })
    test.eq(completion.result, null)
    local tokens = c:request("textDocument/semanticTokens/full", { textDocument = { uri = uri } })
    test.eq(tokens.result, null)
    test.eq(c:stop(), 0)
  end)
end)

test("a template: renaming an input touches only its code", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = PAGE }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    c:ask("textDocument/hover", uri, 4, 8)
    local response = c:request("textDocument/rename", {
      textDocument = { uri = uri }, position = { line = 4, character = 8 }, newName = "member",
    })
    local edit = response.result or {}
    local edits = edit.changes and edit.changes[uri] or {}
    for _, change in ipairs(edit.documentChanges or {}) do
      if change.textDocument.uri == uri then edits = change.edits end
    end
    test.ok(#edits > 0, require("@std.json").encode(response))
    for _, e in ipairs(edits) do
      test.eq(e.range.start.line, 4, require("@std.json").encode(e)) -- `user.nmae`, never the first lines
    end
    test.eq(c:stop(), 0)
  end)
end)

test("a template without declared inputs: its names come from its data, no undefined-global", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"],
    ["views/plain.lt"] =
    "<p><%= title %></p>\n<% local unused = 1 %>\n",
  }
  with_server(files, function(c)
    c:initialize()
    local uri = c:open("views/plain.lt", nil, "lua-template")
    local list = c:diagnostics(uri, has("L3001"))
    test.eq(find(list, "L1001"), nil)
    test.eq(find(list, "L3001").range.start, { line = 1, character = 9 })
    test.eq(c:stop(), 0)
  end)
end)

test("a template is never formatted", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = "<p><%=   x   %></p>\n" }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    test.eq(formatting(c, uri).result, {})
    test.eq(c:stop(), 0)
  end)
end)

test("LuaLS's actions that change its settings change them for the session only: nothing is written", function()
  with_server(LINTED, function(c, dir, cache)
    c:initialize()
    local uri = c:open("src/main.lua")
    local list = c:diagnostics(uri, function(l) return find(l, "L1001") and find(l, "L3001") end)
    local ran = 0
    for _, code in ipairs({ "L1001", "L3001" }) do
      for _, a in ipairs(actions(c, uri, find(list, code))) do
        if a.command and a.command.command:find("setConfig", 1, true) then
          local r = c:request("workspace/executeCommand",
            { command = a.command.command, arguments = a.command.arguments })
          test.eq(r.error, nil)
          ran = ran + 1
        end
      end
    end
    test.ok(ran >= 2, "the actions that mark a global and disable a lint ran")
    -- They apply: undefined_name is a global now.
    c:diagnostics(uri, function(l) return not find(l, "L1001") end)
    test.eq(c:stop(), 0)
    test.eq(fs.is_file(dir .. "/.luarc.json"), false)
    test.eq(fs.is_file(dir .. "/.luarc.jsonc"), false)
  end)
end)

test("a NUL byte in a file of the workspace does not end the server", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"],
    ["src/bad.lua"] = "local s = 1 \0 x\n",
    ["src/main.lua"] =
    "local u = 1\n",
  }
  with_server(files, function(c)
    c:initialize()
    local uri = c:open("src/main.lua")
    c:diagnostics(uri, has("L3001"))
    -- Not opened (the client cannot write a NUL either): LuaLS diagnoses
    -- the workspace, and its message quotes the line.
    c:diagnostics(client.uri(c.dir .. "/src/bad.lua"), function(l) return #l > 0 end)
    test.ok(c.child:running())
    test.eq(c:stop(), 0)
  end)
end)

posix("a project opened through a link keeps its excludes", "symbolic links", function()
  local files = {
    ["Luna.toml"] = LINTED["Luna.toml"] .. '\n[lint]\nexclude = ["src/gen"]\n[fmt]\nexclude = ["src/gen"]\n',
    ["src/main.lua"] = "local unused = 1\n",
    ["src/gen/made.lua"] = UGLY .. "local unused = 1\n",
  }
  client.project(files, function(dir)
    local link = dir .. "-link"
    assert(fs.symlink(dir, link))
    local cache = assert(fs.realpath(assert(fs.temp_dir())))
    local c = client.start(link, cache)
    local ok, err = pcall(function()
      c:initialize()
      local made = c:open("src/gen/made.lua")
      local main = c:open("src/main.lua")
      c:diagnostics(main, has("L3001"))
      test.eq(formatting(c, made).result, {})
      for _, list in ipairs(c.seen_diagnostics[made] or {}) do test.eq(list, {}) end
      test.eq(c:stop(), 0)
    end)
    if c.child:running() then c.child:kill("KILL") end
    fs.remove(link)
    fs.remove(cache, { recursive = true })
    if not ok then error(err, 0) end
  end)
end)

test("messages luna cannot read do not end the server", function()
  with_server(LINTED, function(c)
    c:request("initialize", { processId = require("@std.json").null, workspaceFolders = { 5 }, capabilities = {} })
    test.eq(c:stop(), 0)
  end)
  with_server(LINTED, function(c)
    c:initialize()
    c:notify("textDocument/didOpen", { textDocument = { text = "x", version = 1 } })
    c:notify("textDocument/didChange", { textDocument = { uri = 3 }, contentChanges = "no" })
    c:request("textDocument/formatting", { textDocument = {} })
    local uri = c:open("src/main.lua")
    c:diagnostics(uri, has("L3001"))
    test.eq(c:stop(), 0)
  end)
end)

posix("TERM ends the server, LuaLS with it, and nothing is left in the cache", "no signals: kill ends the process",
  function()
    with_server(LINTED, function(c, _, cache)
      c:initialize()
      c:ask("textDocument/hover", c:open("src/main.lua"), 0, 7)
      test.ok(#client.processes(cache) > 0)
      c.child:kill("TERM")
      test.eq(c:finish(), 1)
      test.eq(client.processes(cache), {})
      test.eq(#fs.list(cache .. "/luals"), 1) -- only meta-<version>
    end)
  end)

-- The diagnostics with `code`, as "line:character" of their starts.
local function starts(list, code)
  local out = {}
  for _, d in ipairs(list) do
    if d.code == code then out[#out + 1] = d.range.start.line .. ":" .. d.range.start.character end
  end
  table.sort(out)
  return out
end

test("a template: tags next to each other keep their columns", function()
  local page = table.concat({
    "<%", "---@param user {name: string}", "%>",
    "<p><%= nope1 %><%= nope2 %></p>",
    "<%= nope4 %><%= nope5 %>",
    "<% if user then %><%= nope6 %><% end %>",
    "<%=nope7%>x<%=nope8%>",
    "",
  }, "\n")
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = page }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    local list = c:diagnostics(uri, function(l) return #starts(l, "L1001") >= 7 end)
    local expected = { "3:7", "3:19", "4:4", "4:16", "5:22", "6:3", "6:14" }
    table.sort(expected)
    test.eq(starts(list, "L1001"), expected)
    test.eq(c:stop(), 0)
  end)
end)

test("a template: the code of its declaring block is code", function()
  local page = "<%\n---@param user {name: string}\nlocal n = user.nmae\nprint(missing1)\n%>\n<p><%= n %></p>\n"
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = page }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    local list = c:diagnostics(uri, function(l) return find(l, "L1002") and find(l, "L1001") end)
    test.eq(starts(list, "L1002"), { "2:15" })
    test.eq(starts(list, "L1001"), { "3:6" })
    local hover = require("@std.json").encode(c:ask("textDocument/hover", uri, 2, 7).result)
    test.ok(hover:find("local n", 1, true), hover)
    test.eq(c:stop(), 0)
  end)
end)

test("a template: rename and references give the template's own places only", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = PAGE }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    c:ask("textDocument/hover", uri, 4, 8)
    local response = c:request("textDocument/rename", {
      textDocument = { uri = uri }, position = { line = 4, character = 8 }, newName = "member",
    })
    local edits = {}
    local edit = response.result or {}
    for _, e in ipairs(edit.changes and edit.changes[uri] or {}) do edits[#edits + 1] = e end
    for _, change in ipairs(edit.documentChanges or {}) do
      if change.textDocument.uri == uri then for _, e in ipairs(change.edits) do edits[#edits + 1] = e end end
    end
    -- PAGE's only use of `user` (line 4): renamed once, its whole name.
    test.eq(#edits, 1, require("@std.json").encode(edits))
    test.eq({ edits[1].range.start, edits[1].range["end"], edits[1].newText },
      { { line = 4, character = 7 }, { line = 4, character = 11 }, "member" })
    local refs = c:request("textDocument/references", {
      textDocument = { uri = uri }, position = { line = 4, character = 8 }, context = { includeDeclaration = true },
    }).result or {}
    for _, r in ipairs(refs) do
      test.ok(r.range.start.line == 4 and r.range.start.character == 7 and r.range["end"].character == 11,
        require("@std.json").encode(r))
    end
    test.eq(c:stop(), 0)
  end)
end)

test("a template: symbols, inlay hints and folding of the generated code are not given", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = PAGE }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    c:ask("textDocument/hover", uri, 4, 8)
    local null = require("@std.json").null
    for _, method in ipairs({ "textDocument/documentSymbol", "textDocument/foldingRange", "textDocument/codeLens" }) do
      test.eq(c:request(method, { textDocument = { uri = uri } }).result, null, method)
    end
    local range = { start = { line = 0, character = 0 }, ["end"] = { line = 6, character = 0 } }
    test.eq(c:request("textDocument/inlayHint", { textDocument = { uri = uri }, range = range }).result, null)
    test.eq(c:stop(), 0)
  end)
end)

test("a template: an empty tag is code (completion as one starts typing)", function()
  local page = "<%\n---@param user {name: string}\n%>\n<p><%=  %></p>\n"
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = page }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    local r = c:ask("textDocument/completion", uri, 3, 7)
    local text = require("@std.json").encode(r.result)
    test.ok(text:find('"user"', 1, true), text)
    test.eq(c:stop(), 0)
  end)
end)

test("a template whose Lua does not compile: E0114 on its line", function()
  with_server({ ["Luna.toml"] = LINTED["Luna.toml"], ["views/page.lt"] = "<p>\n<%= (1 %></p>\n" }, function(c)
    c:initialize()
    local uri = c:open("views/page.lt", nil, "lua-template")
    local list = c:diagnostics(uri, has("E0114"))
    test.eq(starts(list, "E0114"), { "1:0" })
    test.eq(starts(list, "L1000"), {})
    test.eq(c:stop(), 0)
  end)
end)

-- @std.build: only in the build script (internals/specs/build-script.md, decision 6).
local BUILD_PROJECT = {
  ["Luna.toml"] = '[package]\nname = "app"\nversion = "0.1.0"\n',
  ["build.lua"] = 'local build = require("@std.build")\nprint(build.mode)\nbuild.mo\n',
  ["src/main.lua"] = 'local build = require("@std.build")\nprint(build.mode)\n',
}

test("@std.build in build.lua: hover and completion; in any other file: nothing, and L1050", function()
  with_server(BUILD_PROJECT, function(c)
    c:initialize()
    local script = c:open("build.lua")
    local hover = c:ask("textDocument/hover", script, 1, 13)
    local value = hover.result and hover.result.contents and hover.result.contents.value or ""
    test.ok(value:find("What the build optimizes for", 1, true), value)
    local completion = c:ask("textDocument/completion", script, 2, 8)
    local items = completion.result and (completion.result.items or completion.result) or {}
    local labels = {}
    for _, item in ipairs(items) do labels[item.label:match("^[%w_]+")] = true end
    test.ok(labels.module, require("@std.json").encode(completion))
    local list = c:diagnostics(script, function() return true end)
    test.ok(not find(list, "L1050"), require("@std.json").encode(list))
    -- Another file: no types, and the lint says the module is not there.
    local main = c:open("src/main.lua")
    local other = c:ask("textDocument/hover", main, 1, 13)
    local text = other.result and other.result.contents and other.result.contents.value or ""
    test.ok(not text:find("What the build optimizes for", 1, true), text)
    list = c:diagnostics(main, has("L1050"))
    test.ok(find(list, "L1050"))
    test.eq(c:stop(), 0)
  end)
end)

test("a build.lua in a subdirectory is not the build script", function()
  local files = {}
  for name, text in pairs(BUILD_PROJECT) do files[name] = text end
  files["tools/build.lua"] = 'local build = require("@std.build")\nprint(build.mode)\n'
  with_server(files, function(c)
    c:initialize()
    local nested = c:open("tools/build.lua")
    local list = c:diagnostics(nested, has("L1050"))
    test.ok(find(list, "L1050"), require("@std.json").encode(list))
    local script = c:open("build.lua")
    list = c:diagnostics(script, function() return true end)
    test.ok(not find(list, "L1050"), require("@std.json").encode(list))
    test.eq(c:stop(), 0)
  end)
end)

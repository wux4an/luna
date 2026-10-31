-- luna lsp (docs/specs/luna-lsp.md), driven by an LSP client of our own
-- (lib/client.lua) with a deadline on every wait.
local fs = require("@std.fs")
local test = require("@std.test")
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

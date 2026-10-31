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

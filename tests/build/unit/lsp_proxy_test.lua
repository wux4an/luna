-- luna lsp's proxy (luna.cmd.lsp.proxy), without LuaLS: what luna answers
-- itself.
local test = require("@std.test")
local lsp_format = require("luna.cmd.lsp.format")
local proxy = require("luna.cmd.lsp.proxy")

local function new_proxy()
  return proxy.new({ folder = "/nowhere", levels = {}, options = {} })
end

test("a document changed while it is formatted: ContentModified, no edit of the old text", function()
  local p = new_proxy()
  local uri = "file:///nowhere/a.lua"
  p.docs:open(uri, "local  x=1\n", 1)
  local text = lsp_format.text
  -- The change arrives while luna fmt runs (it waits for LuaLS).
  lsp_format.text = function()
    p.docs:change(uri, { { text = "local  y=2\n" } }, 2)
    return "local x = 1\n"
  end
  local ok, response = pcall(p.format, p, { id = 7, params = { textDocument = { uri = uri } } })
  lsp_format.text = text
  assert(ok, response)
  test.eq({ response.id, response.result, response.error.code }, { 7, nil, -32801 })
end)

test("formatting an unchanged document: one edit of all of it", function()
  local p = new_proxy()
  local uri = "file:///nowhere/a.lua"
  p.docs:open(uri, "local  x=1\n", 1)
  local text = lsp_format.text
  lsp_format.text = function() return "local x = 1\n" end
  local response = p:format({ id = 8, params = { textDocument = { uri = uri } } })
  lsp_format.text = text
  test.eq(response.result[1].newText, "local x = 1\n")
  test.eq(response.result[1].range["end"], { line = 1, character = 0 })
end)

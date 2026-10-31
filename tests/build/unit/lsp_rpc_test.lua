-- luna lsp's JSON-RPC framing (luna.cmd.lsp.rpc): Content-Length headers
-- over a stream that arrives in pieces of any size.
local test = require("@std.test")
local rpc = require("luna.cmd.lsp.rpc")

local function frame(body) return "Content-Length: " .. #body .. "\r\n\r\n" .. body end

test("a message is framed with its length in bytes", function()
  test.eq(rpc.frame('{"a":"ñ"}'), 'Content-Length: 10\r\n\r\n{"a":"ñ"}')
end)

test("whole messages come out of one piece", function()
  local reader = rpc.reader()
  test.eq(reader:feed(frame("{}") .. frame("[1]")), { "{}", "[1]" })
end)

test("a message split anywhere comes out once it is whole", function()
  local stream = frame('{"id":1}') .. frame('{"id":2}')
  for cut = 1, #stream - 1 do
    local reader = rpc.reader()
    local got = reader:feed(stream:sub(1, cut))
    for _, m in ipairs(reader:feed(stream:sub(cut + 1))) do got[#got + 1] = m end
    test.eq(got, { '{"id":1}', '{"id":2}' })
  end
end)

test("byte by byte", function()
  local reader, got = rpc.reader(), {}
  for c in frame('{"x":true}'):gmatch(".") do
    for _, m in ipairs(reader:feed(c)) do got[#got + 1] = m end
  end
  test.eq(got, { '{"x":true}' })
end)

test("other headers are allowed, in any case", function()
  local reader = rpc.reader()
  local text = "content-type: application/vscode-jsonrpc; charset=utf-8\r\ncontent-length: 2\r\n\r\n{}"
  test.eq(reader:feed(text), { "{}" })
end)

test("a header block without a length is an error", function()
  local reader = rpc.reader()
  local messages, err = reader:feed("Content-Type: x\r\n\r\n{}")
  test.eq(messages, nil)
  test.ok(err:find("Content-Length", 1, true))
end)

test("a length that is not a number, or too large, is an error", function()
  test.eq(rpc.reader():feed("Content-Length: x\r\n\r\n"), nil)
  test.eq(rpc.reader():feed("Content-Length: 999999999999\r\n\r\n"), nil)
end)

test("an endless header is an error, not a growing buffer", function()
  local messages, err = rpc.reader():feed(("x"):rep(70000))
  test.eq(messages, nil)
  test.ok(err ~= nil)
end)

test("encode: a NUL byte in a string (LuaLS quotes the code) becomes U+FFFD, never an error", function()
  local json = require("@std.json")
  local text = rpc.encode({ params = { message = "bad \0 byte", list = json.array({ "a\0" }) } })
  test.eq(json.decode(text), { params = { message = "bad \239\191\189 byte", list = { "a\239\191\189" } } })
  test.eq(rpc.encode({ a = 1 }), '{"a":1}')
  local decoded = json.decode(rpc.encode({ x = "\0", r = json.null }))
  test.eq({ decoded.x, decoded.r }, { "\239\191\189", json.null })
end)

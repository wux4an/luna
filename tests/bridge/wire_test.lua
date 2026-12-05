-- The bridge's wire format: round trips, hostile payloads, limits, and the SDK's copy agreeing with it
-- (internals/specs/luna-bridge.md).
local wire = require("@std.bridge.internal.wire")
local test = require("@std.test")
local sdk = require("luna.cmd.bridge.sdk.init")

local CASES = {
  { name = "nil", value = nil },
  { name = "booleans", value = { true, false } },
  { name = "integers and floats", value = { 0, 1, -1, 42, 3.5, -0.25, 1e100, 2 ^ 53 } },
  { name = "specials", value = { math.huge, -math.huge } },
  { name = "strings", value = { "", "plain", 'quote " and \\ back', "line\nbreak\r\n", "nul\0byte", "\1\2\31\127", "é ü 日本" } },
  {
    name = "a string of every byte",
    value = (function()
      local bytes = {}
      for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
      return table.concat(bytes)
    end)(),
  },
  { name = "arrays and records", value = { 1, "two", { 3 }, a = 1, b = { c = true }, [10] = "ten", ["with space"] = false } },
  { name = "boolean and number keys", value = { [true] = 1, [false] = 2, [1.5] = 3, [-1] = 4 } },
  { name = "empty table", value = {} },
  { name = "nested", value = { { { { { "deep" } } } } } },
  { name = "a message", value = { id = 7, kind = "call", op = "std", path = { "json", "encode" }, args = { n = 1, { a = { 1, 2 } } } } },
}

test.describe("wire", function()
  test.each(CASES, function(case)
    local text = assert(wire.encode(case.value))
    test.eq(wire.decode(text), case.value)
    -- the SDK writes the same bytes and reads what luna writes, and the other way round
    test.eq(sdk._encode(case.value), text)
    test.eq(sdk._decode(text), case.value)
  end)

  test("nan survives as nan", function()
    local text = assert(wire.encode(0 / 0))
    test.eq(text, "nan")
    local value = wire.decode(text)
    test.ok(value ~= value)
    local from_sdk = sdk._decode(text)
    test.ok(from_sdk ~= from_sdk)
  end)

  test("a nil inside a positional list keeps the others", function()
    local value = wire.decode("{1,nil,3}")
    test.eq(value[1], 1)
    test.eq(value[2], nil)
    test.eq(value[3], 3)
    test.eq(wire.encode({ [1] = 1, [3] = 3 }), "{1,[3]=3}")
  end)

  test("encoding refuses what cannot cross", function()
    test.eq(select(2, wire.encode(function() end)), "a function cannot cross")
    test.eq(select(2, wire.encode({ f = print })), "a function cannot cross")
    local cycle = {}
    cycle.self = cycle
    test.eq(select(2, wire.encode(cycle)), "table with a cycle")
    test.eq(select(2, wire.encode({ [{}] = 1 })), "key of type table")
    test.eq(select(2, sdk._encode(cycle)), "table with a cycle")
    local deep = {}
    local cursor = deep
    for _ = 1, 150 do
      cursor[1] = {}
      cursor = cursor[1]
    end
    test.eq(select(2, wire.encode(deep)), "table nested too deep")
  end)

  test("a shared table is not a cycle", function()
    local shared = { 1 }
    test.eq(wire.encode({ shared, shared }), "{{1},{1}}")
  end)

  test("hostile payloads are refused, by both readers", function()
    local hostile = {
      "", "x", "{", "}", "{1", "{1,}", "{,1}", '"abc', '"a\nb"', '"\\q"', '"\\999"', '"\\12"', "1 ", " 1", "1e", "--1",
      "0x10", "1..2", "{[1]=1,[1]=2}", "{1,[1]=2}", "{[{}]=1}", "{[nil]=1}", "{[nan]=1}", "{a=1}", "{[1]=}",
      "{[1]1}", "nil nil", "function() end", "{os.exit()}", "tostring(1)", "{1}{2}", ("{"):rep(200) .. ("}"):rep(200),
      "1" .. ("0"):rep(60), "infinity", "-in", "tru", '"\0"', "\"\127\"",
    }
    for _, text in ipairs(hostile) do
      local ok = wire.decode(text)
      local value, message = wire.decode(text)
      if text == "nil nil" then
        test.eq(value, nil)
      end
      test.ok(ok == nil and message ~= nil, ("%q was accepted"):format(text))
      local from_sdk, sdk_message = sdk._decode(text)
      test.ok(from_sdk == nil and sdk_message ~= nil, ("the SDK accepted %q"):format(text))
    end
  end)

  test("the reader never evaluates code", function()
    _G.WIRE_RAN = nil
    test.eq(select(2, wire.decode("{(function() WIRE_RAN = true end)()}")) ~= nil, true)
    test.eq(_G.WIRE_RAN, nil)
    test.eq(select(2, sdk._decode("{WIRE_RAN = true}")) ~= nil, true)
  end)

  test("size limits", function()
    local big = ("x"):rep(wire.MAX)
    test.eq(select(2, wire.encode(big)), "message too large")
    test.eq(select(2, wire.decode(('"%s"'):format(big))), "message too large")
    test.eq(select(2, sdk._decode(('"%s"'):format(big))), "message too large")
  end)

  test("frames", function()
    local frame = assert(wire.frame({ "hi" }))
    test.eq(frame, '6\n{"hi"}')
  end)

  test("a reader takes frames that arrive in pieces", function()
    local reader = wire.reader()
    local stream = assert(wire.frame({ a = 1 })) ..
      assert(wire.frame("second")) .. assert(wire.frame({ ("x"):rep(100000) }))
    local got = {}
    for i = 1, #stream, 7 do
      reader:push(stream:sub(i, i + 6))
      while true do
        local ready, value = reader:next()
        test.ok(ready ~= nil, tostring(value))
        if not ready then break end
        got[#got + 1] = value
      end
    end
    test.eq(#got, 3)
    test.eq(got[1], { a = 1 })
    test.eq(got[2], "second")
    test.eq(#got[3][1], 100000)
  end)

  test("a reader refuses what is not a frame", function()
    for _, bytes in ipairs({ "abc\n{}", "\n{}", "123456789\n", "12345678901", "99999999\n", "-1\n", "2\n{}x}" }) do
      local reader = wire.reader()
      reader:push(bytes)
      local ready, message = reader:next()
      if bytes == "2\n{}x}" then
        test.eq(ready, true)
        ready, message = reader:next()
        test.eq(ready, nil)
      else
        test.eq(ready, nil, bytes)
        test.ok(message ~= nil)
      end
    end
    local reader = wire.reader()
    reader:push("3\n{1}")
    test.eq({ reader:next() }, { true, { 1 } })
    reader:push("5\n{}")
    test.eq(reader:next(), false)
    local bad = wire.reader()
    bad:push("2\nxx")
    test.eq(bad:next(), nil)
  end)
end)

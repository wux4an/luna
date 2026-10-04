-- @std.uuid (docs/specs/std-uuid.md): v4 and v7 per RFC 9562, parsing,
-- ULIDs, ordering and uniqueness.
local uuid = require("@std.uuid")
local test = require("@std.test")

local CANONICAL = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"
local CROCKFORD = "^[0-7][0-9A-HJKMNP-TV-Z]+$"

local function hex(s)
    return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end

test.describe("UUID", function()
    test("v4: canonical lowercase, version 4, RFC variant", function()
        for _ = 1, 100 do
            local id = uuid.v4()
            test.ok(id:match(CANONICAL) and id == id:lower(), id)
            test.eq(id:sub(15, 15), "4")
            test.ok(("89ab"):find(id:sub(20, 20), 1, true), id)
            local p = assert(uuid.parse(id))
            test.eq({p.version, p.variant, p.time}, {4, "rfc", nil})
        end
    end)

    test("v7: version 7, timestamp now, strictly increasing", function()
        local before = os.time()
        local previous = uuid.v7()
        for _ = 1, 10000 do
            local id = uuid.v7()
            test.ok(id > previous, "increasing: " .. previous .. " < " .. id)
            previous = id
        end
        local p = assert(uuid.parse(previous))
        test.eq({p.version, p.variant}, {7, "rfc"})
        test.ok(p.time >= before - 1 and p.time <= os.time() + 1, "time " .. p.time)
        test.eq(previous:sub(15, 15), "7")
    end)

    test("RFC 9562's v7 example", function()
        local p = assert(uuid.parse("017F22E2-79B0-7CC3-98C4-DC0C0C07398F"))
        test.eq({p.version, p.variant, p.time}, {7, "rfc", 1645557742})
        test.eq(hex(p.bytes), "017f22e279b07cc398c4dc0c0c07398f")
        test.eq(uuid.format(p.bytes), "017f22e2-79b0-7cc3-98c4-dc0c0c07398f")
    end)

    test("parse accepts upper case, braces and urn:uuid:", function()
        local id = "3f8e2a9c-1b2d-4c3e-8f40-123456789abc"
        for _, form in ipairs({id, id:upper(), "{" .. id .. "}", "urn:uuid:" .. id, "URN:UUID:" .. id:upper()}) do
            local p = uuid.parse(form)
            test.ok(p and uuid.format(p.bytes) == id, form)
            test.ok(uuid.valid(form), form)
        end
    end)

    test("malformed input is invalid", function()
        for _, bad in ipairs({"", "not-a-uuid", "3f8e2a9c1b2d4c3e8f40123456789abc", "3f8e2a9c-1b2d-4c3e-8f40-123456789ab",
            "3f8e2a9c-1b2d-4c3e-8f40-123456789abcd", "3f8e2a9c-1b2d-4c3e-8f40_123456789abc",
            "3f8e2a9g-1b2d-4c3e-8f40-123456789abc", "{3f8e2a9c-1b2d-4c3e-8f40-123456789abc",
            "urn:uuid:{3f8e2a9c-1b2d-4c3e-8f40-123456789abc}"}) do
            local p, message, code = uuid.parse(bad)
            test.eq({p, code}, {nil, "invalid"}, bad)
            test.eq(type(message), "string")
            test.eq(uuid.valid(bad), false)
        end
        test.raises(function() uuid.parse(1) end, "string expected")
    end)

    test("nil and max, variants, format", function()
        test.eq(uuid.nil_uuid, "00000000-0000-0000-0000-000000000000")
        test.eq(uuid.max_uuid, "ffffffff-ffff-ffff-ffff-ffffffffffff")
        test.eq(assert(uuid.parse(uuid.nil_uuid)).variant, "ncs")
        test.eq(assert(uuid.parse(uuid.max_uuid)).variant, "future")
        test.eq(assert(uuid.parse("00000000-0000-1000-c000-000000000000")).variant, "microsoft")
        test.eq(uuid.format(("\0"):rep(16)), uuid.nil_uuid)
        test.raises(function() uuid.format("short") end, "16 bytes")
    end)
end)

test.describe("ULID", function()
    test("format, given time, monotonic", function()
        local id = uuid.ulid()
        test.ok(#id == 26 and id:match(CROCKFORD), id)
        test.eq(uuid.ulid({time = 1469918176.385}):sub(1, 10), "01ARYZ6S41")
        local previous = uuid.ulid()
        for _ = 1, 10000 do
            local current = uuid.ulid()
            test.ok(current > previous, previous .. " < " .. current)
            previous = current
        end
    end)

    test("parse_ulid", function()
        local p = assert(uuid.parse_ulid("01ARZ3NDEKTSV4RRFFQ69G5FAV"))
        test.eq({p.time, hex(p.bytes)}, {1469922850.259, "01563e3ab5d3d6764c61efb99302bd5b"})
        test.eq(hex(assert(uuid.parse_ulid("01arz3ndektsv4rrffq69g5fav")).bytes), hex(p.bytes), "case-insensitive")
        test.eq(hex(assert(uuid.parse_ulid("0lARZ3NDEKTSV4RRFFQ69G5FAV")).bytes), hex(p.bytes), "l reads as 1")
        for _, bad in ipairs({"", "01ARZ3NDEKTSV4RRFFQ69G5FA", "81ARZ3NDEKTSV4RRFFQ69G5FAV", "01ARZ3NDEKTSV4RRFFQ69G5FAU"}) do
            local v, _, code = uuid.parse_ulid(bad)
            test.eq({v, code}, {nil, "invalid"}, bad)
        end
    end)
end)

test.describe("uniqueness", function()
    test("100 000 values of each kind", function()
        for _, make in ipairs({uuid.v4, uuid.v7, uuid.ulid}) do
            local seen, n = {}, 0
            for _ = 1, 100000 do
                local id = make()
                if not seen[id] then
                    seen[id] = true
                    n = n + 1
                end
            end
            test.eq(n, 100000)
        end
    end)

    test("the alias", function()
        test.ok(require("std.uuid") == uuid)
    end)
end)

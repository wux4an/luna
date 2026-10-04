-- @std.uuid: unique identifiers (docs/specs/std-uuid.md). UUID v4 and v7
-- (RFC 9562), parsing and validation, and ULIDs. Random bits come from the
-- system's CSPRNG (@std.random), time from @std.time.
local random = require("@std.random")
local time = require("@std.time")

---@class std.uuid
local uuid = {}

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

-- Milliseconds since the epoch, rounded (a double holds them exactly).
local function milliseconds(seconds)
    return math.floor(seconds * 1000 + 0.5)
end

-- `n` bytes of `value` (an integer below 2^53), big-endian.
local function big_endian(value, n)
    local bytes = {}
    for i = n, 1, -1 do
        bytes[i] = string.char(value % 256)
        value = math.floor(value / 256)
    end
    return table.concat(bytes)
end

-- Adds 1 to a big-endian array of bytes (numbers) whose first byte is at
-- most `top`; returns false on overflow.
local function increment(bytes, top)
    for i = #bytes, 1, -1 do
        local limit = i == 1 and top or 255
        if bytes[i] < limit then
            bytes[i] = bytes[i] + 1
            return true
        end
        bytes[i] = 0
    end
    return false
end

local function random_array(n, top)
    local s, bytes = random.bytes(n), {}
    for i = 1, n do bytes[i] = s:byte(i) end
    bytes[1] = bytes[1] % (top + 1)
    return bytes
end

local HEX = {}
for i = 0, 255 do HEX[i] = ("%02x"):format(i) end

-- 16 byte values -> the canonical string (one concatenation).
local function format16(b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15, b16)
    return HEX[b1] .. HEX[b2] .. HEX[b3] .. HEX[b4] .. "-" .. HEX[b5] .. HEX[b6] .. "-" .. HEX[b7] .. HEX[b8] .. "-"
        .. HEX[b9] .. HEX[b10] .. "-" .. HEX[b11] .. HEX[b12] .. HEX[b13] .. HEX[b14] .. HEX[b15] .. HEX[b16]
end

--- 16 bytes as a canonical UUID string (lowercase, with dashes).
---
--- ```lua
--- uuid.format(("\0"):rep(16))  --> "00000000-0000-0000-0000-000000000000"
--- ```
---@param bytes string
---@return string
function uuid.format(bytes)
    check_string(bytes, 1, "format")
    if #bytes ~= 16 then
        error(("bad argument #1 to 'format' (16 bytes expected, got %d)"):format(#bytes), 2)
    end
    return format16(bytes:byte(1, 16))
end

--- A random UUID (version 4), from the system's CSPRNG.
---
--- ```lua
--- uuid.v4()  --> "3f8e2a9c-1b2d-4c3e-8f40-123456789abc"
--- ```
---@return string
function uuid.v4()
    local b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15, b16 = random.bytes(16):byte(1, 16)
    -- version 4 in the high nibble of byte 7, RFC 9562 variant (10) in byte 9
    return format16(b1, b2, b3, b4, b5, b6, 0x40 + b7 % 16, b8, 0x80 + b9 % 64, b10, b11, b12, b13, b14, b15, b16)
end

-- v7 state: the last millisecond and its 74 random bits (rand_a: 12 bits,
-- rand_b: 62 bits) as a big-endian array whose first byte holds 2 bits.
local v7_ms, v7_bits = -1, nil

--- A time-ordered UUID (version 7): Unix milliseconds, then random bits.
--- Strictly increasing within the process: a call in the same millisecond
--- (or after the clock went back) adds one to the previous random bits
--- (RFC 9562 §6.2, monotonic random).
---
--- ```lua
--- local id = uuid.v7()  -- sorts by creation time
--- ```
---@return string
function uuid.v7()
    local ms = milliseconds(time.now())
    if ms > v7_ms then
        v7_ms, v7_bits = ms, random_array(10, 3)
    elseif not increment(v7_bits, 3) then
        v7_ms, v7_bits = v7_ms + 1, random_array(10, 3)
    end
    -- 74 bits in 10 bytes (top 6 bits zero) -> rand_a (bits 73..62), then
    -- the variant and rand_b (bits 61..0).
    local r = v7_bits
    local rand_a = (r[1] * 256 + r[2]) * 4 + math.floor(r[3] / 64)
    local ms = v7_ms
    local t6 = ms % 256
    ms = (ms - t6) / 256
    local t5 = ms % 256
    ms = (ms - t5) / 256
    local t4 = ms % 256
    ms = (ms - t4) / 256
    local t3 = ms % 256
    ms = (ms - t3) / 256
    local t2 = ms % 256
    local t1 = (ms - t2) / 256
    return format16(t1, t2, t3, t4, t5, t6, 0x70 + math.floor(rand_a / 256), rand_a % 256, 0x80 + r[3] % 64, r[4], r[5],
        r[6], r[7], r[8], r[9], r[10])
end

local VARIANTS = {"ncs", "ncs", "ncs", "ncs", "ncs", "ncs", "ncs", "ncs", "rfc", "rfc", "rfc", "rfc", "microsoft",
    "microsoft", "future", "future"}

--- The fields of a UUID: `{version, variant, bytes, time}` (`time` in
--- seconds for version 7). Accepts upper case, braces and `urn:uuid:`;
--- anything else returns `nil, message, "invalid"`.
---
--- ```lua
--- uuid.parse("017F22E2-79B0-7CC3-98C4-DC0C0C07398F").time  --> 1645557742
--- ```
---@param s string
---@return {version: integer, variant: "ncs"|"rfc"|"microsoft"|"future", bytes: string, time: number?}?
---@return string? message
---@return string? code
function uuid.parse(s)
    check_string(s, 1, "parse")
    local text = s
    if text:sub(1, 9):lower() == "urn:uuid:" then
        text = text:sub(10)
    elseif text:sub(1, 1) == "{" and text:sub(-1) == "}" then
        text = text:sub(2, -2)
    end
    if #text ~= 36 or not text:match("^%x+%-%x+%-%x+%-%x+%-%x+$") or text:sub(9, 9) ~= "-" or text:sub(14, 14) ~= "-"
        or text:sub(19, 19) ~= "-" or text:sub(24, 24) ~= "-" then
        return nil, ("uuid.parse: not a UUID: %q"):format(s), "invalid"
    end
    local h = text:gsub("%-", "")
    local bytes = h:gsub("..", function(x) return string.char(tonumber(x, 16)) end)
    local version = math.floor(bytes:byte(7) / 16)
    local result = {version = version, variant = VARIANTS[math.floor(bytes:byte(9) / 16) + 1], bytes = bytes}
    if version == 7 and result.variant == "rfc" then
        local ms = 0
        for i = 1, 6 do ms = ms * 256 + bytes:byte(i) end
        result.time = ms / 1000
    end
    return result
end

--- Whether `s` is a UUID that `uuid.parse` accepts.
---
--- ```lua
--- uuid.valid("not-a-uuid")  --> false
--- ```
---@param s string
---@return boolean
function uuid.valid(s)
    check_string(s, 1, "valid")
    return uuid.parse(s) ~= nil
end

--- The all-zeros UUID.
uuid.nil_uuid = "00000000-0000-0000-0000-000000000000"
--- The all-ones UUID.
uuid.max_uuid = "ffffffff-ffff-ffff-ffff-ffffffffffff"

local CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
local DECODE = {}
for i = 1, 32 do
    local c = CROCKFORD:sub(i, i)
    DECODE[c], DECODE[c:lower()] = i - 1, i - 1
end
DECODE.I, DECODE.i, DECODE.L, DECODE.l, DECODE.O, DECODE.o = 1, 1, 1, 1, 0, 0

local DIGIT = {}
for i = 0, 31 do DIGIT[i] = CROCKFORD:sub(i + 1, i + 1) end
local scratch = {}

-- 26 Crockford base32 characters: the 48-bit time is exactly the first 10
-- (2 padding bits), and the 80 random bits two groups of 40 bits, 8
-- characters each; every group fits a double exactly.
local function put(n, count, offset)
    for i = offset + count, offset + 1, -1 do
        local d = n % 32
        scratch[i] = DIGIT[d]
        n = (n - d) / 32
    end
end

local function encode_ulid(ms, high, low)
    put(ms, 10, 0)
    put(high, 8, 10)
    put(low, 8, 18)
    return table.concat(scratch, "", 1, 26)
end

-- Bytes `first`..`first + 4` of `bits` as one number (40 bits, exact).
local function forty(bits, first)
    local n = 0
    for i = first, first + 4 do n = n * 256 + bits[i] end
    return n
end

local ulid_ms, ulid_bits = -1, nil

--- A ULID: 48 bits of Unix milliseconds and 80 random bits in 26 Crockford
--- base32 characters; sorts by time. Strictly increasing within the process
--- (the random part is incremented within a millisecond). `opts.time`
--- (seconds) makes one for a given time, outside that sequence.
---
--- ```lua
--- uuid.ulid()                         --> "01J9Z3…" (26 characters)
--- uuid.ulid({time = 1469918176.385})  --> "01ARYZ6S41…"
--- ```
---@param opts? {time?: number}
---@return string
function uuid.ulid(opts)
    local ms, bits
    if opts ~= nil and opts.time ~= nil then
        if type(opts.time) ~= "number" or opts.time < 0 then
            error("uuid.ulid: opts.time must be a non-negative number of seconds", 2)
        end
        ms, bits = milliseconds(opts.time), random_array(10, 255)
    else
        ms = milliseconds(time.now())
        if ms > ulid_ms then
            ulid_ms, ulid_bits = ms, random_array(10, 255)
        elseif not increment(ulid_bits, 255) then
            ulid_ms, ulid_bits = ulid_ms + 1, random_array(10, 255)
        end
        ms, bits = ulid_ms, ulid_bits
    end
    return encode_ulid(ms, forty(bits, 1), forty(bits, 6))
end

--- The fields of a ULID: `{time, bytes}` (`time` in seconds). Decoding is
--- case-insensitive and reads `I`/`L` as 1 and `O` as 0, as Crockford's
--- base32; anything else returns `nil, message, "invalid"`.
---
--- ```lua
--- uuid.parse_ulid("01ARZ3NDEKTSV4RRFFQ69G5FAV").time  --> 1469922850.259
--- ```
---@param s string
---@return {time: number, bytes: string}?
---@return string? message
---@return string? code
function uuid.parse_ulid(s)
    check_string(s, 1, "parse_ulid")
    if #s ~= 26 or not DECODE[s:sub(1, 1)] or DECODE[s:sub(1, 1)] > 7 then
        return nil, ("uuid.parse_ulid: not a ULID: %q"):format(s), "invalid"
    end
    local values = {}
    for i = 1, 26 do
        values[i] = DECODE[s:sub(i, i)]
        if not values[i] then
            return nil, ("uuid.parse_ulid: invalid character %q at position %d"):format(s:sub(i, i), i), "invalid"
        end
    end
    local function number(first, last)
        local n = 0
        for i = first, last do n = n * 32 + values[i] end
        return n
    end
    local ms = number(1, 10)
    return {time = ms / 1000, bytes = big_endian(ms, 6) .. big_endian(number(11, 18), 5) .. big_endian(number(19, 26), 5)}
end

return uuid

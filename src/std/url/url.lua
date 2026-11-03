-- Parses, resolves and builds URLs as browsers do (the WHATWG URL Standard),
-- and works with query strings and percent-encoding.
--
-- A URL is a value: [`parse`] returns one with its parts, and [`build`] makes
-- one from parts. A failure returns `nil, message, code`. Every parser follows
-- the standard, so a URL means the same thing in a browser, a server and a
-- client.
--
-- # Examples
--
-- ```lua
-- local u = assert(url.parse("https://example.com/a/b?x=1"))
-- u.hostname --> "example.com"
-- u.query --> "x=1"
-- ```
--
-- # Topics
--
-- ## Parsing and building
-- - [`parse`]
-- - [`resolve`]
-- - [`build`]
--
-- ## Percent-encoding
-- - [`encode`]
-- - [`decode`]
--
-- ## Query strings
-- - [`query.pairs`]
-- - [`query.parse`]
-- - [`query.encode`]
--
-- ## Hosts
-- - [`punycode_encode`]
-- - [`punycode_decode`]

-- Pure Lua: the standard's state machine, the percent-encode sets and the
-- IPv4, IPv6 and punycode parts (internals/specs/std-url.md).

---@class std.url
local url = {}

local byte, char, sub, format = string.byte, string.char, string.sub, string.format
local concat = table.concat

-- Code points ---------------------------------------------------------------------

-- The input as a list of UTF-8 sequences (one per code point).
local function code_points(s)
  local list = {}
  for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do list[#list + 1] = c end
  return list
end

-- The code point of a UTF-8 sequence.
local function cp(c)
  if not c then return nil end
  local b = byte(c)
  if b < 0x80 then return b end
  if b < 0xE0 then return (b - 0xC0) * 64 + byte(c, 2) - 0x80 end
  if b < 0xF0 then return ((b - 0xE0) * 64 + byte(c, 2) - 0x80) * 64 + byte(c, 3) - 0x80 end
  return (((b - 0xF0) * 64 + byte(c, 2) - 0x80) * 64 + byte(c, 3) - 0x80) * 64 + byte(c, 4) - 0x80
end

local function utf8_char(n)
  if n < 0x80 then return char(n) end
  if n < 0x800 then return char(0xC0 + math.floor(n / 64), 0x80 + n % 64) end
  if n < 0x10000 then
    return char(0xE0 + math.floor(n / 4096), 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64)
  end
  return char(0xF0 + math.floor(n / 262144), 0x80 + math.floor(n / 4096) % 64, 0x80 + math.floor(n / 64) % 64,
    0x80 + n % 64)
end

-- Whether s is well-formed UTF-8 (no stray, overlong or surrogate forms).
local function valid_utf8(s)
  local i, n = 1, #s
  while i <= n do
    local b = byte(s, i)
    local len, min
    if b < 0x80 then
      len, min = 1, 0
    elseif b >= 0xC2 and b <= 0xDF then
      len, min = 2, 0x80
    elseif b >= 0xE0 and b <= 0xEF then
      len, min = 3, 0x800
    elseif b >= 0xF0 and b <= 0xF4 then
      len, min = 4, 0x10000
    else
      return false
    end
    if i + len - 1 > n then return false end
    for k = i + 1, i + len - 1 do
      local cb = byte(s, k)
      if cb < 0x80 or cb > 0xBF then return false end
    end
    local value = cp(sub(s, i, i + len - 1))
    if value < min or value > 0x10FFFF or (value >= 0xD800 and value <= 0xDFFF) then return false end
    i = i + len
  end
  return true
end

local REPLACEMENT = "\239\191\189" -- U+FFFD

-- The input with every invalid UTF-8 sequence (stray, truncated, overlong,
-- surrogate) as U+FFFD: the standard parses scalar values, and a byte that
-- is not one must never move a delimiter.
local function sanitize(s)
  if not s:find("[\128-\255]") then return s end
  local out, i, n = {}, 1, #s
  while i <= n do
    local b = byte(s, i)
    local len = b < 0x80 and 1 or (b >= 0xC2 and b <= 0xDF) and 2 or (b >= 0xE0 and b <= 0xEF) and 3
      or (b >= 0xF0 and b <= 0xF4) and 4 or nil
    local good = len ~= nil and i + len - 1 <= n
    if good and len > 1 then
      for k = i + 1, i + len - 1 do
        local cb = byte(s, k)
        if cb < 0x80 or cb > 0xBF then
          good = false
          break
        end
      end
      if good then
        local value = cp(sub(s, i, i + len - 1))
        local min = len == 2 and 0x80 or len == 3 and 0x800 or 0x10000
        good = value >= min and value <= 0x10FFFF and not (value >= 0xD800 and value <= 0xDFFF)
      end
    end
    if good then
      out[#out + 1] = sub(s, i, i + len - 1)
      i = i + len
    else
      out[#out + 1] = REPLACEMENT
      i = i + 1
    end
  end
  return concat(out)
end

local function is_alpha(c) return c ~= nil and c:find("^%a$") ~= nil end
local function is_digit(c) return c ~= nil and c:find("^%d$") ~= nil end
local function is_hex(c) return c ~= nil and c:find("^%x$") ~= nil end

-- Percent-encoding -------------------------------------------------------------------

-- The percent-encode sets: a function of a code point.
local function set_of(extra)
  local t = {}
  for i = 1, #extra do t[byte(extra, i)] = true end
  return t
end

local C0 = function(n) return n < 0x20 or n > 0x7E end
local function make_set(parent, extra)
  local t = set_of(extra)
  return function(n) return t[n] or parent(n) end
end
local FRAGMENT = make_set(C0, ' "<>`')
local QUERY = make_set(C0, ' "#<>')
local SPECIAL_QUERY = make_set(QUERY, "'")
local PATH = make_set(QUERY, "?`{}")
local USERINFO = make_set(PATH, "/:;=@[\\]^|")
local COMPONENT = make_set(USERINFO, "$%&+,")
local FORM = make_set(COMPONENT, "!'()~")

local function percent_bytes(c)
  return (c:gsub(".", function(b) return format("%%%02X", byte(b)) end))
end

-- Percent-encodes a code point if it is in the set.
local function encode_cp(c, set)
  if set(cp(c)) then return percent_bytes(c) end
  return c
end

local function encode_string(s, set)
  local out = {}
  for _, c in ipairs(code_points(s)) do out[#out + 1] = encode_cp(c, set) end
  return concat(out)
end

-- Percent-decodes bytes (invalid escapes are kept as they are).
local function percent_decode(s)
  return (s:gsub("%%(%x%x)", function(h) return char(tonumber(h, 16)) end))
end

-- Schemes -----------------------------------------------------------------------------

local SPECIAL = { ftp = 21, file = false, http = 80, https = 443, ws = 80, wss = 443 }

local function is_special(scheme) return SPECIAL[scheme] ~= nil end
local function default_port(scheme) return SPECIAL[scheme] or nil end

-- Hosts --------------------------------------------------------------------------------

local FORBIDDEN_HOST = set_of("\0\t\n\r #/:<>?@[\\]^|")
local function forbidden_host(n) return FORBIDDEN_HOST[n] end
local function forbidden_domain(n)
  return FORBIDDEN_HOST[n] or n <= 0x1F or n == 0x25 or n == 0x7F
end

-- IPv6: the 8 pieces, or nil.
local function parse_ipv6(input)
  local c = code_points(input)
  local address = { 0, 0, 0, 0, 0, 0, 0, 0 }
  local piece, compress, i = 1, nil, 1
  if c[i] == ":" then
    if c[i + 1] ~= ":" then return nil end
    i = i + 2
    piece = piece + 1
    compress = piece
  end
  while c[i] do
    if piece == 9 then return nil end
    if c[i] == ":" then
      if compress then return nil end
      i = i + 1
      piece = piece + 1
      compress = piece
    else
      local value, length = 0, 0
      while length < 4 and is_hex(c[i]) do
        value = value * 16 + tonumber(c[i], 16)
        i = i + 1
        length = length + 1
      end
      if c[i] == "." then
        if length == 0 then return nil end
        i = i - length
        if piece > 7 then return nil end
        local seen = 0
        while c[i] do
          local v4 = nil
          if seen > 0 then
            if c[i] == "." and seen < 4 then i = i + 1 else return nil end
          end
          if not is_digit(c[i]) then return nil end
          while is_digit(c[i]) do
            local n = tonumber(c[i])
            if v4 == nil then v4 = n elseif v4 == 0 then return nil else v4 = v4 * 10 + n end
            if v4 > 255 then return nil end
            i = i + 1
          end
          address[piece] = address[piece] * 256 + v4
          seen = seen + 1
          if seen == 2 or seen == 4 then piece = piece + 1 end
        end
        if seen ~= 4 then return nil end
        break
      elseif c[i] == ":" then
        i = i + 1
        if not c[i] then return nil end
      elseif c[i] then
        return nil
      end
      address[piece] = value
      piece = piece + 1
    end
  end
  if compress then
    local swaps = piece - compress
    piece = 8
    while piece ~= 1 and swaps > 0 do
      address[piece], address[compress + swaps - 1] = address[compress + swaps - 1], address[piece]
      piece = piece - 1
      swaps = swaps - 1
    end
  elseif piece ~= 9 then
    return nil
  end
  return address
end

local function serialize_ipv6(address)
  local best_at, best_len, at, len = nil, 1, nil, 0
  for i = 1, 8 do
    if address[i] == 0 then
      if len == 0 then at = i end
      len = len + 1
      if len > best_len then best_at, best_len = at, len end
    else
      len = 0
    end
  end
  local out = {}
  local i = 1
  while i <= 8 do
    if best_at == i then
      out[#out + 1] = i == 1 and "::" or ":"
      i = i + best_len
    else
      out[#out + 1] = format("%x", address[i])
      if i < 8 then out[#out + 1] = ":" end
      i = i + 1
    end
  end
  return "[" .. concat(out) .. "]"
end

-- An IPv4 number: value, whether it was not plain decimal; or nil.
local function ipv4_number(s)
  if s == "" then return nil end
  local radix = 10
  if #s >= 2 and (s:sub(1, 2) == "0x" or s:sub(1, 2) == "0X") then
    s, radix = s:sub(3), 16
  elseif #s >= 2 and s:sub(1, 1) == "0" then
    s, radix = s:sub(2), 8
  end
  if s == "" then return 0 end
  local pattern = radix == 16 and "^%x+$" or radix == 8 and "^[0-7]+$" or "^%d+$"
  if not s:find(pattern) then return nil end
  local n = 0
  for i = 1, #s do n = n * radix + tonumber(s:sub(i, i), 16) end
  return n
end

local function ends_in_number(host)
  local parts = {}
  for part in (host .. "."):gmatch("(.-)%.") do parts[#parts + 1] = part end
  if parts[#parts] == "" then
    if #parts == 1 then return false end
    parts[#parts] = nil
  end
  local last = parts[#parts]
  if last ~= "" and last:find("^%d+$") then return true end
  return ipv4_number(last) ~= nil
end

-- IPv4: the address as a number, or nil.
local function parse_ipv4(input)
  local parts = {}
  for part in (input .. "."):gmatch("(.-)%.") do parts[#parts + 1] = part end
  if parts[#parts] == "" and #parts > 1 then parts[#parts] = nil end
  if #parts > 4 then return nil end
  local numbers = {}
  for i, part in ipairs(parts) do
    local n = ipv4_number(part)
    if not n then return nil end
    numbers[i] = n
  end
  for i = 1, #numbers - 1 do
    if numbers[i] > 255 then return nil end
  end
  if numbers[#numbers] >= 256 ^ (5 - #numbers) then return nil end
  local ipv4 = numbers[#numbers]
  for i = 1, #numbers - 1 do ipv4 = ipv4 + numbers[i] * 256 ^ (4 - i) end
  return ipv4
end

local function serialize_ipv4(n)
  local out = {}
  for i = 4, 1, -1 do
    out[i] = tostring(math.floor(n % 256))
    n = math.floor(n / 256)
  end
  return concat(out, ".")
end

-- Punycode (RFC 3492) -------------------------------------------------------------

local BASE, TMIN, TMAX, SKEW, DAMP, INITIAL_BIAS, INITIAL_N = 36, 1, 26, 38, 700, 72, 128

local function adapt(delta, points, first)
  delta = first and math.floor(delta / DAMP) or math.floor(delta / 2)
  delta = delta + math.floor(delta / points)
  local k = 0
  while delta > math.floor((BASE - TMIN) * TMAX / 2) do
    delta = math.floor(delta / (BASE - TMIN))
    k = k + BASE
  end
  return k + math.floor((BASE - TMIN + 1) * delta / (delta + SKEW))
end

local function digit_char(d)
  return char(d < 26 and 97 + d or 22 + d)
end

local function char_digit(b)
  if b >= 48 and b <= 57 then return b - 22 end
  if b >= 65 and b <= 90 then return b - 65 end
  if b >= 97 and b <= 122 then return b - 97 end
  return nil
end

--- Returns the punycode of a label, without `xn--`, or `nil`.
---
--- `nil` when `label` is not valid UTF-8. Add `xn--` to use the result as a
--- DNS label.
---
--- # Examples
---
--- ```lua
--- url.punycode_encode("bücher") --> "bcher-kva"
--- url.punycode_encode("münchen") --> "mnchen-3ya"
--- url.punycode_encode("\255") --> nil
--- ```
---@param label string a label in UTF-8
---@return string|nil punycode the label in punycode, without `xn--`
function url.punycode_encode(label)
  if sanitize(label) ~= label then return nil end -- not UTF-8
  local points = {}
  for _, c in ipairs(code_points(label)) do points[#points + 1] = cp(c) end
  local out = {}
  for _, n in ipairs(points) do
    if n < 0x80 then out[#out + 1] = char(n) end
  end
  local basic = #out
  local handled = basic
  if basic > 0 then out[#out + 1] = "-" end
  local n, delta, bias = INITIAL_N, 0, INITIAL_BIAS
  while handled < #points do
    local m = math.huge
    for _, p in ipairs(points) do
      if p >= n and p < m then m = p end
    end
    delta = delta + (m - n) * (handled + 1)
    n = m
    for _, p in ipairs(points) do
      if p < n then delta = delta + 1 end
      if p == n then
        local q, k = delta, BASE
        while true do
          local t = k <= bias and TMIN or k >= bias + TMAX and TMAX or k - bias
          if q < t then break end
          out[#out + 1] = digit_char(t + (q - t) % (BASE - t))
          q = math.floor((q - t) / (BASE - t))
          k = k + BASE
        end
        out[#out + 1] = digit_char(q)
        bias = adapt(delta, handled + 1, handled == basic)
        delta = 0
        handled = handled + 1
      end
    end
    delta = delta + 1
    n = n + 1
  end
  return concat(out)
end

--- Returns the label that a punycode string encodes, or `nil`.
---
--- The string has no `xn--`, as [`punycode_encode`] returns it.
---
--- # Examples
---
--- ```lua
--- url.punycode_decode("bcher-kva") --> "bücher"
--- url.punycode_decode("!") --> nil
--- ```
---@param text string punycode, without `xn--`
---@return string|nil label the label in UTF-8
function url.punycode_decode(text)
  local output = {}
  local basic_end = 0
  for i = #text, 1, -1 do
    if sub(text, i, i) == "-" then
      basic_end = i
      break
    end
  end
  for i = 1, basic_end - 1 do
    local b = byte(text, i)
    if b >= 0x80 then return nil end
    output[#output + 1] = b
  end
  local n, i, bias = INITIAL_N, 0, INITIAL_BIAS
  local at = basic_end > 0 and basic_end + 1 or 1
  while at <= #text do
    local old_i, w, k = i, 1, BASE
    while true do
      if at > #text then return nil end
      local digit = char_digit(byte(text, at))
      at = at + 1
      if not digit then return nil end
      i = i + digit * w
      if i > 0x7FFFFFFF then return nil end
      local t = k <= bias and TMIN or k >= bias + TMAX and TMAX or k - bias
      if digit < t then break end
      w = w * (BASE - t)
      k = k + BASE
    end
    bias = adapt(i - old_i, #output + 1, old_i == 0)
    n = n + math.floor(i / (#output + 1))
    if n > 0x10FFFF or (n >= 0xD800 and n <= 0xDFFF) then return nil end
    i = i % (#output + 1)
    table.insert(output, i + 1, n)
    i = i + 1
  end
  local chars = {}
  for k, p in ipairs(output) do chars[k] = utf8_char(p) end
  return concat(chars)
end

-- Domain to ASCII: the part of UTS #46's mapping that needs no table
-- (full-width forms to ASCII, ignored code points dropped, disallowed ones
-- refused, the ideographic dots), lowercase, NFC, and punycode for
-- non-ASCII labels; the rest of the mapping is not included
-- (internals/specs/std-url.md). nil on failure.
local DOTS = { [0x3002] = ".", [0xFF0E] = ".", [0xFF61] = "." }

local function ignored(n)
  return n == 0xAD or n == 0x34F or (n >= 0x180B and n <= 0x180F) or n == 0x200B or n == 0x2060
    or (n >= 0xFE00 and n <= 0xFE0F) or n == 0xFEFF
end

-- Code points UTS #46 maps through NFKC (compatibility forms: superscripts,
-- letterlike symbols, number forms, enclosed and squared characters,
-- ligatures, small and vertical forms, half-width forms, mathematical
-- letters…), and the joiners its CheckJoiners refuses in most places.
-- Without the tables, a host that has one is refused: guessing its mapping
-- could turn "127.0.0.①" into another host than browsers use.
local COMPATIBILITY = {
  { 0xAA, 0xAA }, { 0xB2, 0xB3 }, { 0xB5, 0xB5 }, { 0xB9, 0xBA }, { 0xBC, 0xBE }, { 0x132, 0x133 }, { 0x13F, 0x140 },
  { 0x149, 0x149 }, { 0x17F, 0x17F }, { 0x1C4, 0x1CC }, { 0x1F1, 0x1F3 }, { 0x2B0, 0x2B8 }, { 0x2E0, 0x2E4 },
  { 0x1D2C, 0x1D6A }, { 0x1D78, 0x1D78 }, { 0x1D9B, 0x1DBF }, { 0x2000, 0x200A }, { 0x200C, 0x200D },
  { 0x2024, 0x2026 }, { 0x2033, 0x2037 }, { 0x2070, 0x209F }, { 0x2100, 0x218F }, { 0x2460, 0x24FF },
  { 0x2C7C, 0x2C7D }, { 0x2D6F, 0x2D6F }, { 0x2E9F, 0x2E9F }, { 0x2EF3, 0x2EF3 }, { 0x2F00, 0x2FDF },
  { 0x3131, 0x318E }, { 0x3192, 0x319F }, { 0x3200, 0x33FF }, { 0xA69C, 0xA69D }, { 0xA770, 0xA770 },
  { 0xA7F8, 0xA7F9 }, { 0xAB5C, 0xAB5F }, { 0xF900, 0xFAFF }, { 0xFB00, 0xFB4F }, { 0xFE10, 0xFE1F },
  { 0xFE30, 0xFE6F }, { 0xFF61, 0xFFEF }, { 0x1D400, 0x1D7FF }, { 0x1E030, 0x1E06D }, { 0x1EE00, 0x1EEFF },
  { 0x1F100, 0x1F1FF }, { 0x1F200, 0x1F2FF }, { 0x1FBF0, 0x1FBF9 }, { 0x2F800, 0x2FA1F },
}

local function compatibility(n)
  for _, range in ipairs(COMPATIBILITY) do
    if n >= range[1] and n <= range[2] then return true end
  end
  return false
end

local function disallowed(n)
  return (n >= 0x80 and n <= 0x9F) or n == 0xFFFD or (n >= 0xFDD0 and n <= 0xFDEF) or n % 0x10000 >= 0xFFFE
    or compatibility(n)
end

local function map_domain(domain)
  local parts = {}
  for _, c in ipairs(code_points(domain)) do
    local n = cp(c)
    if DOTS[n] then
      parts[#parts + 1] = "."
    elseif n == 0x3000 then
      parts[#parts + 1] = " " -- then refused: a forbidden host code point
    elseif n >= 0xFF01 and n <= 0xFF5E then
      parts[#parts + 1] = char(n - 0xFEE0) -- full-width ASCII
    elseif disallowed(n) then
      return nil
    elseif not ignored(n) then
      parts[#parts + 1] = c
    end
  end
  local utf8 = require("@std.utf8")
  return utf8.nfc(utf8.lower(concat(parts)) --[[@as string]])
end

local function domain_to_ascii(domain)
  if not domain:find("[\128-\255]") then
    domain = domain:lower()
  else
    domain = map_domain(domain)
    if not domain then return nil end
  end
  local labels = {}
  for label in (domain .. "."):gmatch("(.-)%.") do
    if label:find("[\128-\255]") then
      -- A label of more code points than DNS allows bytes cannot be
      -- one, and punycode's time grows with it: refused.
      if #code_points(label) > 63 then return nil end
      local code = url.punycode_encode(label)
      if not code then return nil end
      label = "xn--" .. code
    elseif label:sub(1, 4) == "xn--" then
      local decoded = url.punycode_decode(label:sub(5))
      if not decoded or not decoded:find("[\128-\255]") or url.punycode_encode(decoded) ~= label:sub(5) then
        return nil -- invalid, or nothing but ASCII
      end
      for _, c in ipairs(code_points(decoded)) do
        if disallowed(cp(c)) or ignored(cp(c)) then return nil end
      end
    end
    labels[#labels + 1] = label
  end
  local result = concat(labels, ".")
  if result == "" then return nil end
  return result
end

-- The host parser: the serialized host, or nil.
local function parse_host(input, opaque)
  if input:sub(1, 1) == "[" then
    if input:sub(-1) ~= "]" then return nil end
    local address = parse_ipv6(input:sub(2, -2))
    return address and serialize_ipv6(address)
  end
  if opaque then
    for _, c in ipairs(code_points(input)) do
      local n = cp(c)
      if n ~= 0x25 and forbidden_host(n) then return nil end
    end
    return encode_string(input, C0)
  end
  local domain = percent_decode(input)
  -- Invalid UTF-8 after decoding becomes U+FFFD in the standard's "UTF-8
  -- decode without BOM", which is never a valid domain.
  if not valid_utf8(domain) then return nil end
  local ascii = domain_to_ascii(domain)
  if not ascii then return nil end
  for i = 1, #ascii do
    if forbidden_domain(byte(ascii, i)) then return nil end
  end
  if ends_in_number(ascii) then
    local ipv4 = parse_ipv4(ascii)
    return ipv4 and serialize_ipv4(ipv4)
  end
  return ascii
end

-- Paths ---------------------------------------------------------------------------------

local function is_windows_letter(s, normalized)
  if #s ~= 2 or not s:sub(1, 1):find("%a") then return false end
  local second = s:sub(2, 2)
  return second == ":" or (not normalized and second == "|")
end

local function starts_with_windows_letter(c, i)
  if not (is_alpha(c[i]) and (c[i + 1] == ":" or c[i + 1] == "|")) then return false end
  local third = c[i + 2]
  return third == nil or third == "/" or third == "\\" or third == "?" or third == "#"
end

local function single_dot(s) return s == "." or s:lower() == "%2e" end
local function double_dot(s)
  s = s:lower()
  return s == ".." or s == ".%2e" or s == "%2e." or s == "%2e%2e"
end

local function shorten(u)
  local path = u.segments
  if u.scheme == "file" and #path == 1 and is_windows_letter(path[1], true) then return end
  path[#path] = nil
end

-- The parser -----------------------------------------------------------------------------

local function copy_segments(list)
  local out = {}
  for i, v in ipairs(list) do out[i] = v end
  return out
end

-- The basic URL parser: a record {scheme, username, password, host, port,
-- segments | opaque, query, fragment}, or nil.
local function basic_parse(input, base)
  input = sanitize(input)
  input = input:gsub("^[%z\1- ]+", ""):gsub("[%z\1- ]+$", ""):gsub("[\t\n\r]", "")
  local c = code_points(input)
  local u = { scheme = "", username = "", password = "", host = nil, port = nil, segments = {} }
  local state = "scheme start"
  local buffer = {}
  local at_sign, inside_brackets, password_token = false, false, false
  local i = 1
  while true do
    local ch = c[i]
    if state == "scheme start" then
      if is_alpha(ch) then
        buffer[#buffer + 1] = ch:lower()
        state = "scheme"
      else
        state = "no scheme"
        i = i - 1
      end
    elseif state == "scheme" then
      if ch and (ch:find("^[%w%+%-%.]$")) then
        buffer[#buffer + 1] = ch:lower()
      elseif ch == ":" then
        u.scheme = concat(buffer)
        buffer = {}
        if u.scheme == "file" then
          state = "file"
        elseif is_special(u.scheme) and base and base.scheme == u.scheme then
          state = "special relative or authority"
        elseif is_special(u.scheme) then
          state = "special authority slashes"
        elseif c[i + 1] == "/" then
          state = "path or authority"
          i = i + 1
        else
          u.opaque = ""
          state = "opaque path"
        end
      else
        buffer = {}
        state = "no scheme"
        i = 0
      end
    elseif state == "no scheme" then
      if not base or (base.opaque and ch ~= "#") then
        return nil
      elseif base.opaque and ch == "#" then
        u.scheme, u.opaque, u.query = base.scheme, base.opaque, base.query
        u.fragment = ""
        state = "fragment"
      elseif base.scheme ~= "file" then
        state = "relative"
        i = i - 1
      else
        state = "file"
        i = i - 1
      end
    elseif state == "special relative or authority" then
      if ch == "/" and c[i + 1] == "/" then
        state = "special authority ignore slashes"
        i = i + 1
      else
        state = "relative"
        i = i - 1
      end
    elseif state == "path or authority" then
      if ch == "/" then
        state = "authority"
      else
        state = "path"
        i = i - 1
      end
    elseif state == "relative" then
      u.scheme = base.scheme
      if ch == "/" then
        state = "relative slash"
      elseif is_special(u.scheme) and ch == "\\" then
        state = "relative slash"
      else
        u.username, u.password, u.host, u.port = base.username, base.password, base.host, base.port
        u.segments, u.query = copy_segments(base.segments), base.query
        if ch == "?" then
          u.query = ""
          state = "query"
        elseif ch == "#" then
          u.fragment = ""
          state = "fragment"
        elseif ch ~= nil then
          u.query = nil
          shorten(u)
          state = "path"
          i = i - 1
        end
      end
    elseif state == "relative slash" then
      if is_special(u.scheme) and (ch == "/" or ch == "\\") then
        state = "special authority ignore slashes"
      elseif ch == "/" then
        state = "authority"
      else
        u.username, u.password, u.host, u.port = base.username, base.password, base.host, base.port
        state = "path"
        i = i - 1
      end
    elseif state == "special authority slashes" then
      if ch == "/" and c[i + 1] == "/" then
        state = "special authority ignore slashes"
        i = i + 1
      else
        state = "special authority ignore slashes"
        i = i - 1
      end
    elseif state == "special authority ignore slashes" then
      if ch ~= "/" and ch ~= "\\" then
        state = "authority"
        i = i - 1
      end
    elseif state == "authority" then
      if ch == "@" then
        if at_sign then table.insert(buffer, 1, "%40") end
        at_sign = true
        local user, pass = { u.username }, { u.password }
        for _, b in ipairs(buffer) do
          if b == ":" and not password_token then
            password_token = true
          else
            local list = password_token and pass or user
            list[#list + 1] = encode_cp(b, USERINFO)
          end
        end
        u.username, u.password = concat(user), concat(pass)
        buffer = {}
      elseif ch == nil or ch == "/" or ch == "?" or ch == "#" or (is_special(u.scheme) and ch == "\\") then
        if at_sign and #buffer == 0 then return nil end
        i = i - #buffer - 1
        buffer = {}
        state = "host"
      else
        buffer[#buffer + 1] = ch
      end
    elseif state == "host" or state == "hostname" then
      if ch == ":" and not inside_brackets then
        if #buffer == 0 then return nil end
        local host = parse_host(concat(buffer), not is_special(u.scheme))
        if not host then return nil end
        u.host = host
        buffer = {}
        state = "port"
      elseif ch == nil or ch == "/" or ch == "?" or ch == "#" or (is_special(u.scheme) and ch == "\\") then
        i = i - 1
        if is_special(u.scheme) and #buffer == 0 then return nil end
        local host = parse_host(concat(buffer), not is_special(u.scheme))
        if not host then return nil end
        u.host = host
        buffer = {}
        state = "path start"
      else
        if ch == "[" then inside_brackets = true end
        if ch == "]" then inside_brackets = false end
        buffer[#buffer + 1] = ch
      end
    elseif state == "port" then
      if is_digit(ch) then
        buffer[#buffer + 1] = ch
      elseif ch == nil or ch == "/" or ch == "?" or ch == "#" or (is_special(u.scheme) and ch == "\\") then
        if #buffer > 0 then
          local port = tonumber(concat(buffer))
          if port > 65535 then return nil end
          u.port = port ~= default_port(u.scheme) and port or nil
          buffer = {}
        end
        state = "path start"
        i = i - 1
      else
        return nil
      end
    elseif state == "file" then
      u.scheme = "file"
      u.host = ""
      if ch == "/" or ch == "\\" then
        state = "file slash"
      elseif base and base.scheme == "file" then
        u.host, u.segments, u.query = base.host, copy_segments(base.segments), base.query
        if ch == "?" then
          u.query = ""
          state = "query"
        elseif ch == "#" then
          u.fragment = ""
          state = "fragment"
        elseif ch ~= nil then
          u.query = nil
          if not starts_with_windows_letter(c, i) then
            shorten(u)
          else
            u.segments = {}
          end
          state = "path"
          i = i - 1
        end
      else
        state = "path"
        i = i - 1
      end
    elseif state == "file slash" then
      if ch == "/" or ch == "\\" then
        state = "file host"
      else
        if base and base.scheme == "file" then
          u.host = base.host
          if not starts_with_windows_letter(c, i) and base.segments[1]
            and is_windows_letter(base.segments[1], true) then
            u.segments[#u.segments + 1] = base.segments[1]
          end
        end
        state = "path"
        i = i - 1
      end
    elseif state == "file host" then
      if ch == nil or ch == "/" or ch == "\\" or ch == "?" or ch == "#" then
        i = i - 1
        if is_windows_letter(concat(buffer), false) then
          state = "path"
        elseif #buffer == 0 then
          u.host = ""
          state = "path start"
        else
          local host = parse_host(concat(buffer), false)
          if not host then return nil end
          if host == "localhost" then host = "" end
          u.host = host
          buffer = {}
          state = "path start"
        end
      else
        buffer[#buffer + 1] = ch
      end
    elseif state == "path start" then
      if is_special(u.scheme) then
        state = "path"
        if ch ~= "/" and ch ~= "\\" then i = i - 1 end
      elseif ch == "?" then
        u.query = ""
        state = "query"
      elseif ch == "#" then
        u.fragment = ""
        state = "fragment"
      elseif ch ~= nil then
        state = "path"
        if ch ~= "/" then i = i - 1 end
      elseif u.host == nil then
        -- nothing: an empty path
      end
    elseif state == "path" then
      local special = is_special(u.scheme)
      if ch == nil or ch == "/" or (special and ch == "\\") or ch == "?" or ch == "#" then
        local segment = concat(buffer)
        if double_dot(segment) then
          shorten(u)
          if ch ~= "/" and not (special and ch == "\\") then
            u.segments[#u.segments + 1] = ""
          end
        elseif single_dot(segment) and ch ~= "/" and not (special and ch == "\\") then
          u.segments[#u.segments + 1] = ""
        elseif not single_dot(segment) then
          if u.scheme == "file" and #u.segments == 0 and is_windows_letter(segment, false) then
            segment = segment:sub(1, 1) .. ":"
          end
          u.segments[#u.segments + 1] = segment
        end
        buffer = {}
        if ch == "?" then
          u.query = ""
          state = "query"
        elseif ch == "#" then
          u.fragment = ""
          state = "fragment"
        end
      else
        buffer[#buffer + 1] = encode_cp(ch, PATH)
      end
    elseif state == "opaque path" then
      if ch == "?" or ch == "#" or ch == nil then
        u.opaque = u.opaque .. concat(buffer)
        buffer = {}
      end
      if ch == "?" then
        u.query = ""
        state = "query"
      elseif ch == "#" then
        u.fragment = ""
        state = "fragment"
      elseif ch == " " then
        local next_ch = c[i + 1]
        buffer[#buffer + 1] = (next_ch == "?" or next_ch == "#") and "%20" or " "
      elseif ch ~= nil then
        buffer[#buffer + 1] = encode_cp(ch, C0)
      end
    elseif state == "query" then
      if ch == "#" or ch == nil then
        local set = is_special(u.scheme) and SPECIAL_QUERY or QUERY
        local parts = {}
        for _, b in ipairs(buffer) do parts[#parts + 1] = encode_cp(b, set) end
        u.query = (u.query or "") .. concat(parts)
        buffer = {}
        if ch == "#" then
          u.fragment = ""
          state = "fragment"
        end
      else
        buffer[#buffer + 1] = ch
      end
    elseif state == "fragment" then
      if ch ~= nil then
        buffer[#buffer + 1] = encode_cp(ch, FRAGMENT)
      else
        u.fragment = u.fragment .. concat(buffer)
        buffer = {}
      end
    end
    -- The standard's loop: done when the pointer is still past the end
    -- after the state ran (a state may move it back from there).
    if i > #c then break end
    i = i + 1
  end
  -- An opaque path ending in spaces before a query or fragment that is
  -- gone keeps them as typed.
  return u
end

-- Serializing --------------------------------------------------------------------------

local function path_string(u)
  if u.opaque then return u.opaque end
  local out = {}
  for i, segment in ipairs(u.segments) do out[i] = "/" .. segment end
  return concat(out)
end

local function host_string(u)
  if u.host == nil then return nil end
  if u.port then return u.host .. ":" .. u.port end
  return u.host
end

local function href_of(u)
  local out = { u.scheme, ":" }
  if u.host ~= nil then
    out[#out + 1] = "//"
    if u.username ~= "" or u.password ~= "" then
      out[#out + 1] = u.username
      if u.password ~= "" then out[#out + 1] = ":" .. u.password end
      out[#out + 1] = "@"
    end
    out[#out + 1] = host_string(u)
  elseif not u.opaque and #u.segments > 1 and u.segments[1] == "" then
    out[#out + 1] = "/."
  end
  out[#out + 1] = path_string(u)
  if u.query then out[#out + 1] = "?" .. u.query end
  if u.fragment then out[#out + 1] = "#" .. u.fragment end
  return concat(out)
end

local function origin_of(u)
  if u.scheme == "blob" then
    local inner = basic_parse(path_string(u))
    if inner and (inner.scheme == "http" or inner.scheme == "https") then return origin_of(inner) end
    return "null"
  end
  if is_special(u.scheme) and u.scheme ~= "file" then
    return u.scheme .. "://" .. host_string(u)
  end
  return "null"
end

-- The API ---------------------------------------------------------------------------------

--- A parsed URL: its parts, and `tostring(u)` is its href.
---
--- A URL cannot be changed: [`parse`] with a base, or [`build`], makes a new
--- one. Each part is percent-encoded where the standard encodes it.
---
--- # Examples
---
--- ```lua
--- local u = assert(url.parse("HTTPS://ana:pw@Example.COM:443/a/./b/../c?x=1#top"))
--- u.href --> "https://ana:pw@example.com/a/c?x=1#top"
--- u.port --> nil
--- u.origin --> "https://example.com"
--- tostring(u) == u.href --> true
--- ```
---@class std.url.URL
---@field href string the whole URL, serialized as the standard does
---@field scheme string the scheme in lowercase, without ":"
---@field username string the user name, percent-encoded; `""` when absent
---@field password string the password, percent-encoded; `""` when absent
---@field hostname string|nil the host without the port; `[::1]` for IPv6
---@field host string|nil hostname and ":port"
---@field port integer|nil nil when absent or the scheme's default
---@field path string the path, percent-encoded; `/` when a URL with a host has none
---@field query string|nil without "?"; nil without one
---@field fragment string|nil without "#"; nil without one
---@field origin string scheme, host and port; `null` when there is no origin, as for `mailto:`
---@field package record table
local URL = {}
URL.__index = URL

--- The href of the URL: the whole address as text.
---
--- # Examples
---
--- ```lua
--- local u = assert(url.parse("https://example.com/a/b?x=1"))
--- tostring(u) --> "https://example.com/a/b?x=1"
--- ```
URL.__tostring = function(self) return self.href end

--- Returns `true` when two URLs have the same href.
---
--- # Examples
---
--- ```lua
--- local a = assert(url.parse("HTTPS://Example.COM/a"))
--- local b = assert(url.parse("https://example.com/a"))
--- a == b --> true
--- ```
URL.__eq = function(a, b) return a.href == b.href end

local function new_url(record)
  local u = setmetatable({
    href = href_of(record),
    scheme = record.scheme,
    username = record.username,
    password = record.password,
    hostname = record.host,
    host = host_string(record),
    port = record.port,
    path = path_string(record),
    query = record.query,
    fragment = record.fragment,
    origin = origin_of(record),
    record = record,
  }, URL)
  return u
end

local function record_of(base, func)
  if base == nil then return nil end
  if getmetatable(base) == URL then return base.record end
  if type(base) ~= "string" then
    error(("bad argument #2 to '%s' (a URL or a string expected, got %s)"):format(func, type(base)), 3)
  end
  local record = basic_parse(base)
  if not record then return false end
  return record
end

--- Parses a URL as the WHATWG URL Standard does, relative to `base` when given.
---
--- A relative `input` needs a `base`. The result has the parts of the URL as
--- fields: see [`URL`].
---
--- # Examples
---
--- ```lua
--- local u = assert(url.parse("https://example.com/a/b?x=1"))
--- u.hostname --> "example.com"
--- u.path --> "/a/b"
--- ```
---
--- With a base, a relative reference resolves against it:
---
--- ```lua
--- url.parse("../d?y", "https://example.com/a/b/c").href --> "https://example.com/a/d?y"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `input` is not a URL, or `base` is a string that is not one.
---
--- ```lua
--- local u, message, code = url.parse("http://[::1")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `input` is not a string, or `base` is neither a URL nor a string.
---@param input string the URL text, absolute or relative to `base`
---@param base? std.url.URL|string a base URL to resolve a relative `input` against
---@return std.url.URL|nil url the parsed URL
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function url.parse(input, base)
  if type(input) ~= "string" then
    error(("bad argument #1 to 'parse' (string expected, got %s)"):format(type(input)), 2)
  end
  local base_record = record_of(base, "parse")
  if base_record == false then
    return nil, ("url.parse: the base %q is not a URL"):format(base), "invalid"
  end
  local record = basic_parse(input, base_record or nil)
  if not record then return nil, ("url.parse: %q is not a URL"):format(input), "invalid" end
  return new_url(record)
end

--- Resolves `relative` against `base`, and returns the resulting href.
---
--- It is [`parse`] with a base, keeping only the href.
---
--- # Examples
---
--- ```lua
--- url.resolve("https://example.com/a/b", "../x") --> "https://example.com/x"
--- url.resolve("https://example.com/a/b", "//cdn.example/app.js") --> "https://cdn.example/app.js"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `relative` does not resolve to a URL.
---
--- ```lua
--- local href, message, code = url.resolve("https://example.com", "http://[::1")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `base` is neither a URL nor a string, or `relative` is not a string.
---@param base std.url.URL|string the base URL
---@param relative string the reference to resolve
---@return string|nil href the resolved URL, serialized
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function url.resolve(base, relative)
  if type(relative) ~= "string" then
    error(("bad argument #2 to 'resolve' (string expected, got %s)"):format(type(relative)), 2)
  end
  if type(base) ~= "string" and getmetatable(base) ~= URL then
    error(("bad argument #1 to 'resolve' (a URL or a string expected, got %s)"):format(type(base)), 2)
  end
  local u, message, code = url.parse(relative, base)
  if not u then return nil, message, code end
  return u.href
end

--- Percent-encodes `s` for one component of a URL.
---
--- Letters, digits and the characters the standard leaves alone stay. Every
--- other byte, `/` included, becomes `%XX`. Use it for a query value or a path
--- segment, not for a whole URL.
---
--- # Examples
---
--- ```lua
--- url.encode("a b/c") --> "a%20b%2Fc"
--- url.encode("ünï") --> "%C3%BCn%C3%AF"
--- ```
---@param s string the text to encode, as bytes
---@return string encoded the encoded text
function url.encode(s)
  if type(s) ~= "string" then error("bad argument #1 to 'encode' (string expected)", 2) end
  return (s:gsub(".", function(b)
    local n = byte(b)
    if n >= 0x80 or COMPONENT(n) then return format("%%%02X", n) end
  end))
end

--- Decodes the `%XX` escapes of `s`.
---
--- Other bytes stay as they are, and so does an escape that is not two hex
--- digits. A `+` stays a `+`: [`query.parse`] reads it as a space.
---
--- # Examples
---
--- ```lua
--- url.decode("a%20b") --> "a b"
--- url.decode("a+b") --> "a+b"
--- url.decode("%zz") --> "%zz"
--- ```
---@param s string the text with escapes
---@return string decoded the text with its escapes decoded
function url.decode(s)
  if type(s) ~= "string" then error("bad argument #1 to 'decode' (string expected)", 2) end
  return percent_decode(s)
end

-- Query strings (application/x-www-form-urlencoded) -----------------------------------

--- The functions for query strings (`application/x-www-form-urlencoded`).
---
--- A query string is the part after `?`, with `name=value` pairs joined by
--- `&`, as a form sends it: `+` is a space and `%XX` is a byte.
url.query = {}

local function form_decode(s)
  return percent_decode((s:gsub("%+", " ")))
end

local function form_encode(s)
  return (s:gsub(".", function(b)
    local n = byte(b)
    if n == 0x20 then return "+" end
    if n >= 0x80 or FORM(n) then return format("%%%02X", n) end
  end))
end

--- Returns every pair of a query string, in order, as `{name, value}` lists.
---
--- A name without `=` has the value `""`. A leading `?` is skipped.
---
--- # Examples
---
--- ```lua
--- url.query.pairs("a=1&b=&a=3") --> {{"a", "1"}, {"b", ""}, {"a", "3"}}
--- url.query.pairs("?a=1") --> {{"a", "1"}}
--- ```
---@param s string a query, with or without its "?"
---@return string[][] pairs every `{name, value}` pair, in order
function url.query.pairs(s)
  if type(s) ~= "string" then error("bad argument #1 to 'pairs' (string expected)", 2) end
  s = s:gsub("^%?", "")
  local list = {}
  for part in (s .. "&"):gmatch("(.-)&") do
    if part ~= "" then
      local name, value = part:match("^([^=]*)=(.*)$")
      if not name then name, value = part, "" end
      list[#list + 1] = { form_decode(name), form_decode(value) }
    end
  end
  return list
end

--- Returns a query string as a table, with one entry per name.
---
--- A name seen once gives a string. A name seen more than once gives a list
--- of its values, in order.
---
--- # Examples
---
--- ```lua
--- url.query.parse("a=1&b=2&a=3") --> {a = {"1", "3"}, b = "2"}
--- ```
---@param s string a query, with or without its "?"
---@return table<string, string|string[]> values the values by name
function url.query.parse(s)
  local result = {}
  for _, pair in ipairs(url.query.pairs(s)) do
    local name, value = pair[1], pair[2]
    local seen = result[name]
    if seen == nil then
      result[name] = value
    elseif type(seen) == "table" then
      seen[#seen + 1] = value
    else
      result[name] = { seen, value }
    end
  end
  return result
end

--- Builds a query string from a table of names, or from a list of pairs.
---
--- The names of a table come out sorted; a list of values repeats its name.
--- A list of `{name, value}` pairs is kept in order. Values are strings,
--- numbers or booleans.
---
--- # Examples
---
--- ```lua
--- url.query.encode({q = "a b", tag = {"x", "y"}}) --> "q=a+b&tag=x&tag=y"
--- url.query.encode({{"q", "a b"}, {"n", 3}}) --> "q=a+b&n=3"
--- ```
---
--- # Raises
---
--- Raises if a value is not a string, number or boolean, or if the table
--- mixes pairs and names.
---@param t table names and values, or a list of `{name, value}` pairs
---@return string query the query string, without "?"
function url.query.encode(t)
  if type(t) ~= "table" then error("bad argument #1 to 'encode' (table expected)", 2) end
  local function text(value)
    local kind = type(value)
    if kind ~= "string" and kind ~= "number" and kind ~= "boolean" then
      error(("bad argument #1 to 'encode' (a value must be a string, number or boolean, got %s)"):format(kind), 3)
    end
    return tostring(value)
  end
  local pairs_list = {}
  if type(t[1]) == "table" then
    for key, pair in pairs(t) do
      if type(key) ~= "number" or type(pair) ~= "table" then
        error("bad argument #1 to 'encode' (a list of {name, value} pairs, or a table of names, not both)", 2)
      end
    end
    for _, pair in ipairs(t) do pairs_list[#pairs_list + 1] = { text(pair[1]), text(pair[2]) } end
  else
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do
      local value = t[key]
      if type(value) == "table" then
        for _, v in ipairs(value) do pairs_list[#pairs_list + 1] = { text(key), text(v) } end
      else
        pairs_list[#pairs_list + 1] = { text(key), text(value) }
      end
    end
  end
  local out = {}
  for _, pair in ipairs(pairs_list) do
    out[#out + 1] = form_encode(pair[1]) .. "=" .. form_encode(pair[2])
  end
  return concat(out, "&")
end

local LITERAL_PATH = make_set(PATH, "#%\\")
local LITERAL_FRAGMENT = make_set(FRAGMENT, "%")

local function build_error(why)
  return nil, "url.build: " .. why, "invalid"
end

--- Builds a URL from its parts, and returns its href.
---
--- The href is what [`parse`] gives back for the same parts. `path` and
--- `fragment` are literal text: every `%` in them is encoded. `query` is a
--- table for [`query.encode`], or a query string as it goes in a URL. A part
--- never changes another: a hostname must be a host by itself.
---
--- # Examples
---
--- ```lua
--- local parts = {scheme = "https", hostname = "example.com", path = "/a b", query = {q = "lua"}}
--- url.build(parts) --> "https://example.com/a%20b?q=lua"
--- ```
---
--- With a port and a fragment:
---
--- ```lua
--- local parts = {scheme = "https", hostname = "example.com", port = 8443, path = "x", fragment = "top"}
--- url.build(parts) --> "https://example.com:8443/x#top"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the parts do not make a URL, such as a special scheme with no hostname.
---
--- ```lua
--- local href, message, code = url.build({scheme = "https"})
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if there is no `scheme`, if `port` is not from 0 to 65535, or if a
--- `username` or a `password` has no `hostname`.
---@param parts {scheme: string, username?: string, password?: string, hostname?: string, port?: integer, path?: string, query?: string|table, fragment?: string} the parts: `scheme` is required, the others are optional
---@return string|nil href the URL built, or `nil` when the parts do not make one
---@return string? message why it failed
---@return string? code `invalid`, see Errors
function url.build(parts)
  if type(parts) ~= "table" or type(parts.scheme) ~= "string" then
    error("bad argument #1 to 'build' (a table with a scheme expected)", 2)
  end
  local port = parts.port
  if port ~= nil and (type(port) ~= "number" or port % 1 ~= 0 or port < 0 or port > 65535) then
    error(("bad argument #1 to 'build' (port: an integer from 0 to 65535 expected, got %s)"):format(tostring(port)), 2)
  end
  if (parts.username or parts.password) and not parts.hostname then
    error("bad argument #1 to 'build' (a username or password needs a hostname)", 2)
  end
  local scheme = parts.scheme:lower()
  local special = is_special(scheme)
  local out = { scheme, ":" }
  if parts.hostname ~= nil then
    local hostname = parts.hostname
    if type(hostname) ~= "string" then error("bad argument #1 to 'build' (hostname: string expected)", 2) end
    if hostname:find(":", 1, true) and hostname:sub(1, 1) ~= "[" then hostname = "[" .. hostname .. "]" end
    -- The hostname alone must be a host: "a@b" or "a/b" would move it.
    if hostname == "" and special or not parse_host(sanitize(hostname), not special) then
      return build_error(("%q is not a host"):format(parts.hostname))
    end
    out[#out + 1] = "//"
    if parts.username or parts.password then
      out[#out + 1] = encode_string(sanitize(parts.username or ""), USERINFO)
      if parts.password then out[#out + 1] = ":" .. encode_string(sanitize(parts.password), USERINFO) end
      out[#out + 1] = "@"
    end
    out[#out + 1] = hostname
    if port then out[#out + 1] = ":" .. tostring(port) end
  elseif special and scheme ~= "file" then
    return build_error(("a %s URL needs a hostname"):format(scheme))
  end
  -- path and fragment are literal text: "%" and "\" are encoded too.
  local path = sanitize(parts.path or "")
  if parts.hostname and path ~= "" and path:sub(1, 1) ~= "/" then path = "/" .. path end
  if not parts.hostname and path:sub(1, 2) == "//" then
    return build_error(("the path %q would be read as a host"):format(path))
  end
  out[#out + 1] = encode_string(path, LITERAL_PATH)
  local query = parts.query
  if type(query) == "table" then query = url.query.encode(query) end
  if query then out[#out + 1] = "?" .. encode_string(sanitize(query), make_set(SPECIAL_QUERY, "#")) end
  if parts.fragment then out[#out + 1] = "#" .. encode_string(sanitize(parts.fragment), LITERAL_FRAGMENT) end
  local href = concat(out)
  local u, message, code = url.parse(href)
  if not u then return nil, (message:gsub("^url%.parse", "url.build")), code end
  return u.href
end

return url

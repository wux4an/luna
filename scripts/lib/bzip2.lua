-- bzip2 decompression in plain Lua 5.1. @std.compress has gzip, zlib, brotli and
-- zstd but not bzip2, and two of scripts/deps.lock's archives (Mbed TLS and
-- TF-PSA-Crypto) are .tar.bz2: `luna task prepare` unpacks them with this. It
-- is made for that one use (about 20 s for Mbed TLS's 68 MB of tar): bit
-- operations from @std.bit, a lookup table for short Huffman codes, arrays
-- filled in order, and the CRC computed in C by @std.hash. It checks every
-- block's CRC and the stream's.

local bzip2 = {}

local bit = require("@std.bit")
local hash = require("@std.hash")
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift

local floor = math.floor
local POW = {}
for i = 0, 52 do POW[i] = 2 ^ i end

-- bzip2's CRC-32 is the MSB-first one (polynomial 0x04C11DB7). With every byte's
-- bits reversed it is the reflected CRC-32 that @std.hash computes (zlib's),
-- reflected itself: this way the CRC runs in C, on whole pieces.
local REVERSED = {}
for i = 0, 255 do
  local r = 0
  for k = 0, 7 do
    if band(rshift(i, k), 1) == 1 then r = r + POW[7 - k] end
  end
  REVERSED[string.char(i)] = string.char(r)
end

local function reflect32(x)
  local r = 0
  for k = 0, 31 do
    if band(rshift(x, k), 1) == 1 then r = r + POW[31 - k] end
  end
  return r
end

-- Codes this long or shorter are decoded with one lookup.
local FAST = 10

-- the canonical Huffman decoding tables of a list of code lengths (index 0..alpha-1)
local function tables(lengths, alpha)
  local min, max = 32, 0
  for i = 0, alpha - 1 do
    if lengths[i] > max then max = lengths[i] end
    if lengths[i] < min then min = lengths[i] end
  end
  local count, perm, at = {}, {}, 0
  for length = min, max do
    count[length] = 0
    for i = 0, alpha - 1 do
      if lengths[i] == length then
        perm[at] = i
        at = at + 1
        count[length] = count[length] + 1
      end
    end
  end
  local limit, first_code, first_index = {}, {}, {}
  local code, index = 0, 0
  for length = min, max do
    first_code[length], first_index[length] = code, index
    limit[length] = (code + count[length]) * POW[max - length]
    code, index = (code + count[length]) * 2, index + count[length]
  end
  -- fast[first FAST bits] = symbol * 32 + length, for the codes of up to FAST bits
  local fast = {}
  for length = min, math.min(max, FAST) do
    local span = POW[FAST - length]
    for k = 0, count[length] - 1 do
      local start = (first_code[length] + k) * span
      local entry = perm[first_index[length] + k] * 32 + length
      for slot = start, start + span - 1 do fast[slot] = entry end
    end
  end
  return {
    min = min, max = max, limit = limit, first_code = first_code, first_index = first_index, perm = perm, fast = fast,
  }
end

---Decompresses a whole bzip2 stream.
---@param data string
---@return string? bytes
---@return string? message
function bzip2.decompress(data)
  local pos, acc, nbits = 1, 0, 0
  local size = #data
  local byte = string.byte

  -- n <= 16; acc keeps the last 32 bits read, of which the low nbits are unread
  local function bits(n)
    while nbits < n do
      acc = bor(lshift(acc, 8), byte(data, pos) or 0)
      pos = pos + 1
      nbits = nbits + 8
    end
    nbits = nbits - n
    return band(rshift(acc, nbits), POW[n] - 1)
  end
  local function bits24()
    local high = bits(12)
    return high * 4096 + bits(12)
  end

  if data:sub(1, 3) ~= "BZh" then return nil, "not a bzip2 stream" end
  local level = tonumber(data:sub(4, 4))
  if not level or level < 1 then return nil, "bad bzip2 header" end
  pos = 5
  local block_max = level * 100000
  local out, stream_crc = {}, 0
  -- filled in order once, so they are arrays, not hash tables, and reused by every block
  local block, next_ = {}, {}
  for i = 1, block_max do
    block[i], next_[i] = 0, 0
  end

  while true do
    local magic_a = bits24()
    local magic_b = bits24()
    if pos > size + 6 then return nil, "truncated bzip2 stream" end
    if magic_a == 0x177245 and magic_b == 0x385090 then
      local want = bits(16) * 65536 + bits(16)
      if want ~= stream_crc then return nil, "bzip2: stream CRC mismatch" end
      return table.concat(out)
    end
    if magic_a ~= 0x314159 or magic_b ~= 0x265359 then return nil, "bzip2: bad block header" end
    local block_crc = bits(16) * 65536 + bits(16)
    if bits(1) == 1 then return nil, "bzip2: randomised blocks are not supported" end
    local origin = bits24()

    -- the bytes in use
    local used_groups, in_use = bits(16), {}
    for group = 0, 15 do
      if floor(used_groups / POW[15 - group]) % 2 == 1 then
        local map = bits(16)
        for i = 0, 15 do
          if floor(map / POW[15 - i]) % 2 == 1 then in_use[#in_use + 1] = group * 16 + i end
        end
      end
    end
    if #in_use == 0 then return nil, "bzip2: no symbols" end
    local alpha = #in_use + 2

    -- the tables and the selectors
    local groups = bits(3)
    if groups < 2 or groups > 6 then return nil, "bzip2: bad number of tables" end
    local nselectors = bits(15)
    if nselectors < 1 then return nil, "bzip2: no selectors" end
    local order, selectors = {}, {}
    for i = 1, groups do order[i] = i - 1 end
    for i = 1, nselectors do
      local j = 0
      while bits(1) == 1 do
        j = j + 1
        if j >= groups then return nil, "bzip2: bad selector" end
      end
      local value = order[j + 1]
      table.remove(order, j + 1)
      table.insert(order, 1, value)
      selectors[i] = value
    end
    local coding = {}
    for t = 0, groups - 1 do
      local lengths, current = {}, bits(5)
      for symbol = 0, alpha - 1 do
        while true do
          if current < 1 or current > 20 then return nil, "bzip2: bad code length" end
          if bits(1) == 0 then break end
          if bits(1) == 0 then current = current + 1 else current = current - 1 end
        end
        lengths[symbol] = current
      end
      coding[t] = tables(lengths, alpha)
    end

    -- the symbols: run lengths (RUNA, RUNB) and move-to-front indices
    local mtf = {}
    for i = 1, #in_use do mtf[i] = in_use[i] end
    local n = 0
    local end_of_block = alpha - 1
    local run, run_bit = 0, 1
    local selector, left, table_ = 0, 0, nil
    while true do
      if left == 0 then
        selector = selector + 1
        if selector > nselectors then return nil, "bzip2: out of selectors" end
        table_ = coding[selectors[selector]]
        left = 50
      end
      left = left - 1
      -- one symbol: a lookup for short codes, else find the length from the limits
      while nbits < 20 do
        acc = bor(lshift(acc, 8), byte(data, pos) or 0)
        pos = pos + 1
        nbits = nbits + 8
      end
      local entry = table_.fast[band(rshift(acc, nbits - FAST), 1023)]
      local symbol
      if entry then
        nbits = nbits - entry % 32
        symbol = (entry - entry % 32) / 32
      else
        local max = table_.max
        local peek = band(rshift(acc, nbits - max), POW[max] - 1)
        local limit, length = table_.limit, table_.min
        while length < max and peek >= limit[length] do length = length + 1 end
        if peek >= limit[length] then return nil, "bzip2: bad Huffman code" end
        nbits = nbits - length
        local code = band(rshift(acc, nbits), POW[length] - 1)
        symbol = table_.perm[table_.first_index[length] + code - table_.first_code[length]]
        if not symbol then return nil, "bzip2: bad Huffman code" end
      end

      if symbol <= 1 then
        run = run + run_bit * (symbol + 1)
        run_bit = run_bit * 2
      else
        if run > 0 then
          if n + run > block_max then return nil, "bzip2: block too long" end
          local value = mtf[1]
          for i = n + 1, n + run do block[i] = value end
          n, run, run_bit = n + run, 0, 1
        end
        if symbol == end_of_block then break end
        if n >= block_max then return nil, "bzip2: block too long" end
        local value = mtf[symbol]
        for k = symbol, 2, -1 do mtf[k] = mtf[k - 1] end
        mtf[1] = value
        n = n + 1
        block[n] = value
      end
    end
    if origin >= n then return nil, "bzip2: bad origin" end

    -- the Burrows-Wheeler transform undone
    local counts = {}
    for i = 0, 255 do counts[i] = 0 end
    for i = 1, n do counts[block[i]] = counts[block[i]] + 1 end
    local start, total = {}, 0
    for i = 0, 255 do
      start[i] = total
      total = total + counts[i]
    end
    for i = 1, n do
      local b = block[i]
      local at = start[b] + 1
      next_[at] = i
      start[b] = at
    end

    -- the bytes, and the first run-length encoding undone (four equal bytes, then a count)
    local pieces, piece, np = {}, {}, 0
    local crc, previous, same = 0, -1, 0
    local at = next_[origin + 1]
    local i = 1
    while i <= n do
      local value = block[at]
      at = next_[at]
      i = i + 1
      if same == 4 then
        -- `value` is a repeat count of the byte before
        for _ = 1, value do
          np = np + 1
          piece[np] = previous
        end
        same, previous = 0, -1
      else
        if value == previous then same = same + 1 else same = 1 end
        previous = value
        np = np + 1
        piece[np] = value
      end
      if np >= 4096 then
        local text = string.char(unpack(piece, 1, np))
        crc = hash.crc32((text:gsub(".", REVERSED)), crc)
        pieces[#pieces + 1] = text
        np = 0
      end
    end
    if np > 0 then
      local text = string.char(unpack(piece, 1, np))
      crc = hash.crc32((text:gsub(".", REVERSED)), crc)
      pieces[#pieces + 1] = text
    end
    crc = reflect32(crc)
    if crc ~= block_crc then return nil, "bzip2: block CRC mismatch" end
    stream_crc = bxor(bor(lshift(stream_crc, 1), rshift(stream_crc, 31)), crc) % 4294967296
    out[#out + 1] = table.concat(pieces)
  end
end

return bzip2

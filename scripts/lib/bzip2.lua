-- bzip2 decompression in plain Lua 5.1. @std.compress has gzip, zlib, brotli and
-- zstd but not bzip2, and two of scripts/deps.lock's archives (Mbed TLS and
-- TF-PSA-Crypto) are .tar.bz2: `luna task prepare` unpacks them with this. It
-- is slow (seconds for a few megabytes) and made for that one use; it checks
-- every block's CRC and the stream's.

local bzip2 = {}

local floor = math.floor
local POW = {}
for i = 0, 52 do POW[i] = 2 ^ i end

-- xor of two bytes by table, and of two 32-bit numbers by their bytes.
local XOR8 = {}
for a = 0, 255 do
  for b = 0, 255 do
    local x, y, result, bit = a, b, 0, 1
    for _ = 1, 8 do
      if x % 2 ~= y % 2 then result = result + bit end
      x, y, bit = floor(x / 2), floor(y / 2), bit * 2
    end
    XOR8[a * 256 + b] = result
  end
end

local function xor32(a, b)
  local a0, a1, a2, a3 = a % 256, floor(a / 256) % 256, floor(a / 65536) % 256, floor(a / 16777216)
  local b0, b1, b2, b3 = b % 256, floor(b / 256) % 256, floor(b / 65536) % 256, floor(b / 16777216)
  return XOR8[a0 * 256 + b0] + XOR8[a1 * 256 + b1] * 256 + XOR8[a2 * 256 + b2] * 65536
    + XOR8[a3 * 256 + b3] * 16777216
end

-- CRC-32 of bzip2 (MSB first, polynomial 0x04C11DB7), one table of 256 entries.
local CRC = {}
for i = 0, 255 do
  local c = i * 16777216
  for _ = 1, 8 do
    if c >= 2147483648 then
      c = xor32((c - 2147483648) * 2, 0x04C11DB7)
    else
      c = c * 2
    end
  end
  CRC[i] = c
end

-- crc = (crc << 8) ^ table[(crc >> 24) ^ byte]
local function crc_update(crc, byte)
  local index = XOR8[floor(crc / 16777216) * 256 + byte]
  return xor32((crc % 16777216) * 256, CRC[index])
end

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
  return { min = min, max = max, limit = limit, first_code = first_code, first_index = first_index, perm = perm }
end

---Decompresses a whole bzip2 stream.
---@param data string
---@return string? bytes
---@return string? message
function bzip2.decompress(data)
  local pos, acc, nbits = 1, 0, 0
  local size = #data
  local byte = string.byte

  local function bits(n)
    while nbits < n do
      acc = acc * 256 + (byte(data, pos) or 0)
      pos = pos + 1
      nbits = nbits + 8
    end
    nbits = nbits - n
    local value = floor(acc / POW[nbits])
    acc = acc - value * POW[nbits]
    return value
  end

  if data:sub(1, 3) ~= "BZh" then return nil, "not a bzip2 stream" end
  local level = tonumber(data:sub(4, 4))
  if not level or level < 1 then return nil, "bad bzip2 header" end
  pos = 5
  local block_max = level * 100000
  local out, stream_crc = {}, 0

  while true do
    local magic_a, magic_b = bits(24), bits(24)
    if pos > size + 6 then return nil, "truncated bzip2 stream" end
    if magic_a == 0x177245 and magic_b == 0x385090 then
      local want = bits(16) * 65536 + bits(16)
      if want ~= stream_crc then return nil, "bzip2: stream CRC mismatch" end
      return table.concat(out)
    end
    if magic_a ~= 0x314159 or magic_b ~= 0x265359 then return nil, "bzip2: bad block header" end
    local block_crc = bits(16) * 65536 + bits(16)
    if bits(1) == 1 then return nil, "bzip2: randomised blocks are not supported" end
    local origin = bits(24)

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
    local block, n = {}, 0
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
      -- one symbol: peek `max` bits and find the length
      local max = table_.max
      while nbits < max do
        acc = acc * 256 + (byte(data, pos) or 0)
        pos = pos + 1
        nbits = nbits + 8
      end
      local peek = floor(acc / POW[nbits - max])
      local limit, length = table_.limit, table_.min
      while length < max and peek >= limit[length] do length = length + 1 end
      if peek >= limit[length] then return nil, "bzip2: bad Huffman code" end
      nbits = nbits - length
      local code = floor(acc / POW[nbits])
      acc = acc - code * POW[nbits]
      local symbol = table_.perm[table_.first_index[length] + code - table_.first_code[length]]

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
        table.remove(mtf, symbol)
        table.insert(mtf, 1, value)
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
    local next_ = {}
    for i = 1, n do
      local b = block[i]
      next_[start[b]] = i - 1
      start[b] = start[b] + 1
    end

    -- the bytes, and the first run-length encoding undone (four equal bytes, then a count)
    local pieces, piece, np = {}, {}, 0
    local crc, previous, same = 0xFFFFFFFF, -1, 0
    local at = next_[origin]
    local i = 1
    while i <= n do
      local value = block[at + 1]
      at = next_[at]
      i = i + 1
      if same == 4 then
        -- `value` is a repeat count of the byte before
        for _ = 1, value do
          np = np + 1
          piece[np] = previous
          crc = crc_update(crc, previous)
        end
        same, previous = 0, -1
      else
        if value == previous then same = same + 1 else same = 1 end
        previous = value
        np = np + 1
        piece[np] = value
        crc = crc_update(crc, value)
      end
      if np >= 4096 then
        pieces[#pieces + 1] = string.char(unpack(piece, 1, np))
        np = 0
      end
    end
    if np > 0 then pieces[#pieces + 1] = string.char(unpack(piece, 1, np)) end
    crc = xor32(crc, 0xFFFFFFFF)
    if crc ~= block_crc then return nil, "bzip2: block CRC mismatch" end
    stream_crc = xor32((stream_crc % 2147483648) * 2 + floor(stream_crc / 2147483648), crc)
    out[#out + 1] = table.concat(pieces)
  end
end

return bzip2

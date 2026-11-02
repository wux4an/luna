-- Whether two texts are the same program (internals/specs/luna-fmt.md): their
-- bytecode, read from Lua 5.1's dump, is equal once what only says where
-- things are (line numbers) is left out. Code, constants (every string and
-- number, to the byte), nested functions, parameters, local and upvalue
-- names all count. A first line that starts with `#` (a shebang) is
-- blanked first, as luaL_loadfile does.
local internal = require("luna.internal")

-- A dump with its line information dropped (header checked: 64-bit
-- little-endian, as luna's own); nil when it is not one.
local function normalize(dump)
  if dump:sub(1, 12) ~= "\27Lua\81\0\1\4\8\4\8\0" then return nil end
  local at, out = 13, {}
  local function bytes(n)
    local s = dump:sub(at, at + n - 1)
    at = at + n
    return s
  end
  local function int()
    local a, b, c, d = dump:byte(at, at + 3)
    at = at + 4
    return a + b * 256 + c * 65536 + d * 16777216
  end
  local function string()
    local lo = int()
    local hi = int()
    return bytes(lo + hi * 4294967296)
  end
  local function func()
    out[#out + 1] = string() -- source
    int() -- linedefined
    int() -- lastlinedefined
    out[#out + 1] = bytes(4) -- nups, numparams, is_vararg, maxstacksize
    local n = int()
    out[#out + 1] = n .. ":" .. bytes(n * 4) -- code
    n = int()
    out[#out + 1] = "k" .. n
    for _ = 1, n do
      local kind = bytes(1)
      out[#out + 1] = kind
      if kind == "\1" then
        out[#out + 1] = bytes(1)
      elseif kind == "\3" then
        out[#out + 1] = bytes(8)
      elseif kind == "\4" then
        out[#out + 1] = string()
      end
    end
    n = int()
    out[#out + 1] = "p" .. n
    for _ = 1, n do func() end
    n = int()
    bytes(n * 4) -- lineinfo
    n = int()
    out[#out + 1] = "l" .. n
    for _ = 1, n do
      out[#out + 1] = string()
      out[#out + 1] = bytes(8) -- startpc, endpc
    end
    n = int()
    out[#out + 1] = "u" .. n
    for _ = 1, n do out[#out + 1] = string() end
  end
  func()
  return table.concat(out, "\0")
end

-- The normalized bytecode of `text`, or nil when it does not compile.
local function program(text)
  local compiled = internal.compile((text:gsub("^#[^\n]*", "", 1)), "=same")
  return compiled and normalize(compiled.bytecode)
end

---Whether `before` and `after` compile to the same program; `before`
---not compiling gives nil (nothing can be said).
---@param before string
---@param after string
---@return boolean? same
return function(before, after)
  local a = program(before)
  if not a then return nil end
  return a == program(after)
end

-- @std.utf8: text as characters (docs/specs/std-utf8.md). Lua 5.3's
-- `utf8` library in Lua 5.1, plus validation, slicing and sanitizing. A
-- mixed module: the work is in the native core (src/std/utf8/native.c,
-- @std.utf8.native); this file is the annotated API.
--
-- Decoding is strict (RFC 3629): overlongs, surrogates and values above
-- U+10FFFF are invalid everywhere. Text arguments must be strings.
local core = require("@std.utf8.native")

---@class std.utf8
local utf8 = {}

--- A pattern that matches exactly one UTF-8 character (for `string.gmatch`).
---
--- ```lua
--- for c in ("año"):gmatch(utf8.charpattern) do print(c) end
--- ```
utf8.charpattern = core.charpattern

--- The characters of the code points, concatenated.
---
--- ```lua
--- utf8.char(97, 241, 111)  --> "año"
--- ```
---@param ... integer
---@return string
function utf8.char(...) return core.char(...) end

--- An iterator over `position, codepoint` of each character; raises on
--- invalid UTF-8.
---
--- ```lua
--- for p, c in utf8.codes("año") do print(p, c) end  --> 1 97, 2 241, 4 111
--- ```
---@param s string
---@return fun(s: string, i: integer): integer, integer
---@return string
---@return integer
function utf8.codes(s) return core.codes(s) end

--- The code points of the characters that start between bytes `i`
--- (default 1) and `j` (default `i`); raises on invalid UTF-8.
---
--- ```lua
--- utf8.codepoint("año", 1, -1)  --> 97, 241, 111
--- ```
---@param s string
---@param i? integer
---@param j? integer
---@return integer ...
function utf8.codepoint(s, i, j) return core.codepoint(s, i, j) end

--- The number of characters that start between bytes `i` and `j`, or
--- `nil` and the position of the first invalid byte.
---
--- ```lua
--- utf8.len("año")      --> 3
--- utf8.len("a\255")    --> nil, 2
--- ```
---@param s string
---@param i? integer
---@param j? integer
---@return integer? count
---@return integer? position
function utf8.len(s, i, j) return core.len(s, i, j) end

--- The byte position where the `n`-th character counted from byte `i`
--- starts (`n = 0`: the character that contains `i`), or `nil`.
---
--- ```lua
--- utf8.offset("año", 3)  --> 4
--- ```
---@param s string
---@param n integer
---@param i? integer
---@return integer?
function utf8.offset(s, n, i) return core.offset(s, n, i) end

--- `true`, or `false` and the byte position of the first invalid sequence.
---
--- ```lua
--- utf8.valid("año")     --> true
--- utf8.valid("ab\255")  --> false, 3
--- ```
---@param s string
---@return boolean
---@return integer? position
function utf8.valid(s) return core.valid(s) end

--- Like `string.sub`, by characters (negative indexes count from the end).
--- Invalid UTF-8 returns `nil, message, "invalid"`.
---
--- ```lua
--- utf8.sub("añoñ", 2, 3)  --> "ño"
--- utf8.sub("añoñ", -2)    --> "oñ"
--- ```
---@param s string
---@param i integer
---@param j? integer
---@return string? text
---@return string? message
---@return string? code
function utf8.sub(s, i, j) return core.sub(s, i, j) end

--- The characters in reverse order. Invalid UTF-8 returns
--- `nil, message, "invalid"`.
---
--- ```lua
--- utf8.reverse("año")  --> "oña"
--- ```
---@param s string
---@return string? text
---@return string? message
---@return string? code
function utf8.reverse(s) return core.reverse(s) end

--- `s` with every invalid sequence (each maximal invalid subpart, as Unicode
--- recommends) replaced by `replacement` (default U+FFFD, "�").
---
--- ```lua
--- utf8.sanitize("a\255b")       --> "a�b"
--- utf8.sanitize("a\255b", "?")  --> "a?b"
--- ```
---@param s string
---@param replacement? string
---@return string
function utf8.sanitize(s, replacement) return core.sanitize(s, replacement) end

return utf8

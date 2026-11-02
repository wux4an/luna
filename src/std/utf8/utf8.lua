-- @std.utf8: text as characters (internals/specs/std-utf8.md). Lua 5.3's
-- `utf8` library in Lua 5.1, plus validation, slicing, sanitizing, display
-- width, case mapping and normalization, with Unicode tables generated from
-- the UCD pinned in scripts/deps.lock. A mixed module: the work is in the
-- native core (src/std/utf8/native.c, @std.utf8.native); this file is the
-- annotated API.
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

--- The version of the Unicode Character Database behind `width`, the case
--- functions and normalization, e.g. `"17.0.0"`.
utf8.unicode = core.unicode

--- Terminal columns: 2 for East Asian Wide and Fullwidth characters (CJK,
--- emoji), 0 for combining marks, format and control characters, 1 for the
--- rest. Invalid UTF-8 returns `nil, message, "invalid"`.
---
--- ```lua
--- utf8.width("日本")       --> 4
--- utf8.width("e\204\129")  --> 1 (e + combining acute)
--- ```
---@param s string
---@return integer? columns
---@return string? message
---@return string? code
function utf8.width(s) return core.width(s) end

--- `s` cut to at most `columns` columns, never in the middle of a
--- character, with `tail` (e.g. `"…"`) appended and counted when it is
--- cut. Invalid UTF-8 returns `nil, message, "invalid"`.
---
--- ```lua
--- utf8.truncate("hello world", 8, "…")  --> "hello w…"
--- utf8.truncate("日本語", 5, "…")        --> "日本…"
--- ```
---@param s string
---@param columns integer
---@param tail? string
---@return string? text
---@return string? message
---@return string? code
function utf8.truncate(s, columns, tail) return core.truncate(s, columns, tail) end

--- Full Unicode uppercase (`ß` → `SS`), without locale rules. Invalid UTF-8
--- returns `nil, message, "invalid"`.
---
--- ```lua
--- utf8.upper("straße")  --> "STRASSE"
--- ```
---@param s string
---@return string? text
---@return string? message
---@return string? code
function utf8.upper(s) return core.upper(s) end

--- Full Unicode lowercase, without locale rules (no final sigma). Invalid
--- UTF-8 returns `nil, message, "invalid"`.
---
--- ```lua
--- utf8.lower("ÀÉÎ")  --> "àéî"
--- ```
---@param s string
---@return string? text
---@return string? message
---@return string? code
function utf8.lower(s) return core.lower(s) end

--- Full case folding, for caseless comparison: equal folds mean equal
--- ignoring case. Invalid UTF-8 returns `nil, message, "invalid"`.
---
--- ```lua
--- utf8.fold("Straße") == utf8.fold("STRASSE")  --> true
--- ```
---@param s string
---@return string? text
---@return string? message
---@return string? code
function utf8.fold(s) return core.fold(s) end

--- Canonical composition (NFC), the usual form for storage and comparison.
--- Invalid UTF-8 returns `nil, message, "invalid"`.
---
--- ```lua
--- utf8.nfc("e\204\129") == "é"  --> true
--- ```
---@param s string
---@return string? text
---@return string? message
---@return string? code
function utf8.nfc(s) return core.nfc(s) end

--- Canonical decomposition (NFD). Invalid UTF-8 returns
--- `nil, message, "invalid"`.
---
--- ```lua
--- utf8.nfd("é") == "e\204\129"  --> true
--- ```
---@param s string
---@return string? text
---@return string? message
---@return string? code
function utf8.nfd(s) return core.nfd(s) end

return utf8

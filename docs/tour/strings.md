---
title: Strings and patterns
order: 60
---

# Strings and patterns

By the end of this page you can use the `string` module, format text, and search and replace with Lua patterns. Strings have a metatable, so `s:upper()` is `string.upper(s)`. A literal needs parentheses: `("ab"):rep(3)`.

## Basic functions

Positions start at 1, and a negative position counts from the end. `sub(i, j)` includes both ends:

```lua
local s = "hello"
s:sub(2, 4) --> "ell"
s:sub(-3) --> "llo"
s:upper() --> "HELLO"
s:reverse() --> "olleh"
("ab"):rep(3) --> "ababab"
("abc"):byte(1, -1) --> 97, 98, 99
string.char(72, 105) --> "Hi"
```

## Formatting

`string.format` works like C's `printf`. `%d` cuts off a fraction. `%s` takes strings and numbers, and raises an error for `nil` and tables, so wrap them in `tostring`. `%q` writes a string as Lua code:

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%q"):format('say "hi"') --> '"say \\"hi\\""'
("%s"):format(nil) --> error: string expected, got nil
```

## Finding text

`find(pattern, init, plain)` returns the first and last position of the first match, or `nil`. With `plain` true, it reads no patterns. `match` returns the matched text, or the captures:

```lua
("hello world"):find("wor") --> 7, 9
("a.b"):find(".", 1, true) --> 2, 2
("config.toml"):match("%.(%w+)$") --> "toml"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Character classes

| Class | Matches | Complement |
|---|---|---|
| `.` | any character | |
| `%a` | letter | `%A` |
| `%d` | digit | `%D` |
| `%l` `%u` | lower, upper-case letter | `%L` `%U` |
| `%s` | white space | `%S` |
| `%w` | letter or digit | `%W` |
| `%p` | punctuation | `%P` |
| `%c` | control character | `%C` |
| `%x` | hexadecimal digit | `%X` |

`%` before a non-letter matches that character: `%.` is a dot, `%%` a percent sign. A set `[...]` matches one listed character, with ranges and classes. `[^...]` matches any other:

```lua
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
```

## Repetition, anchors and captures

A quantifier applies to one class or set, never to a group: `*` (zero or more), `+` (one or more), `-` (zero or more, as few as possible) and `?` (zero or one). `^` anchors to the start and `$` to the end. `()` captures, and empty `()` captures a position:

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("hello"):match("()ll()") --> 3, 5
```

Two more items: `%bxy` matches a balanced pair, and `%f[set]` is a frontier, the place where the previous character is not in `set` and the next one is (it works in Lua 5.1 but the manual does not document it):

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Iterating and replacing

`gmatch` returns an iterator over the matches (the captures, or the whole match). `gsub(pattern, replacement, max)` returns the string and the number of replacements. In a replacement string, `%1` to `%9` insert captures, `%0` the whole match and `%%` a percent sign. A table is looked up with the first capture, and a function is called with the captures; `nil` or `false` keeps the match:

```lua
local found = {}
for key, value in ("a=1, b=2"):gmatch("(%w+)=(%w+)") do
  found[#found + 1] = key .. ":" .. value
end
table.concat(found, " ") --> "a:1 b:2"

("hello world"):gsub("(%w+) (%w+)", "%2 %1") --> "world hello", 1
("$name is $age"):gsub("%$(%w+)", {name = "ada", age = 36}) --> "ada is 36", 2
("a1b2"):gsub("%d", function(d) return d * 2 end) --> "a2b4", 2
```

## Patterns are not regular expressions

Patterns have no alternation, no repeated groups and no `{n,m}`. A `|` is an ordinary character:

```lua
("dog"):find("cat|dog") --> nil
```

For regular expressions, use [`@std.regex`](../std/text.md) (PCRE2). For grammars, use [`@std.peg`](../std/text.md).

## Building a long string

Every `..` copies both sides, so appending in a loop gets slow. Collect the pieces in a table and join them once:

```lua
local lines = {}
for i = 1, 3 do lines[#lines + 1] = ("line %d"):format(i) end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Next: [Errors](errors.md).

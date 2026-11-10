---
title: Strings and patterns
order: 60
---

# Strings and patterns

By the end of this page you can use the `string` module, format text, and search and replace with Lua patterns. Strings are values with a metatable, so you call the functions of `string` as methods: `s:upper()` is `string.upper(s)`.

## Basic functions

Positions start at 1. A negative position counts from the end, so `-1` is the last byte. `sub(i, j)` takes the bytes from `i` to `j`, both included:

```lua
local s = "hello"
s:sub(2, 4) --> "ell"
s:sub(-3) --> "llo"
s:sub(2, -2) --> "ell"
s:sub(10) --> ""
s:upper() --> "HELLO"
s:len() --> 5
s:reverse() --> "olleh"
("ab"):rep(3) --> "ababab"
```

A literal string needs parentheses before the colon: `("ab"):rep(3)`. A variable does not.

`byte` returns the numeric values of bytes, and `char` builds a string from them:

```lua
("A"):byte() --> 65
("abc"):byte(1, -1) --> 97, 98, 99
string.char(72, 105) --> "Hi"
```

## Formatting

`string.format` works like C's `printf`. The directive `%d` takes a number and cuts off a fraction. `%s` takes a string or a number, and raises an error for other values. `%q` writes a string as Lua code:

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%s is %d"):format("ada", 36) --> "ada is 36"
("%q"):format('say "hi"\n') --> '"say \\"hi\\"\\\n"'
("100%%"):format() --> "100%"
("%s"):format(nil) --> error: string expected, got nil
```

Wrap other values in `tostring` when you format them with `%s`.

## Finding text

`find(pattern, init, plain)` returns the first and last position of the first match, or `nil`. With `plain` set to `true`, it searches for the text itself and reads no patterns:

```lua
("hello world"):find("wor") --> 7, 9
("hello world"):find("xyz") --> nil
("a.b"):find(".", 1, true) --> 2, 2
("a.b"):find("%.") --> 2, 2
```

`match(pattern)` returns the text of the match instead. If the pattern has captures, `match` returns them:

```lua
("config.toml"):match("%.(%w+)$") --> "toml"
("key=value"):match("(%w+)=(%w+)") --> "key", "value"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Character classes

A pattern is a sequence of items. A single character matches itself, except the special characters `^$()%.[]*+-?`. These classes match one character:

| Class | Matches | Complement |
|---|---|---|
| `.` | any character | |
| `%a` | letter | `%A` |
| `%d` | digit | `%D` |
| `%l` | lower-case letter | `%L` |
| `%u` | upper-case letter | `%U` |
| `%s` | white space | `%S` |
| `%w` | letter or digit | `%W` |
| `%p` | punctuation | `%P` |
| `%c` | control character | `%C` |
| `%x` | hexadecimal digit | `%X` |

`%` followed by any non-letter character matches that character itself: `%.` is a dot and `%%` is a percent sign.

A set `[...]` matches one of the characters listed. It accepts ranges and classes. `[^...]` matches any other character:

```lua
("ada42"):match("%a+") --> "ada"
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
("price: $5"):match("%$(%d)") --> "5"
```

## Repetition

An item can be followed by a quantifier. It applies to one character class or set, never to a group:

- `*` matches zero or more, as many as possible.
- `+` matches one or more, as many as possible.
- `-` matches zero or more, as few as possible.
- `?` matches zero or one.

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("colour"):match("colou?r") --> "colour"
```

## Anchors, captures and special items

`^` at the start of a pattern anchors it to the start of the string. `$` at the end anchors it to the end. Parentheses capture. Empty parentheses `()` capture a position:

```lua
("hello"):match("^he") --> "he"
("hello"):match("^el") --> nil
("hello"):match("lo$") --> "lo"
("hello"):match("()ll()") --> 3, 5
```

Two more items help with real text:

- `%bxy` matches a balanced pair that starts with `x` and ends with `y`.
- `%f[set]` is a frontier: it matches the empty place where the previous character is not in `set` and the next one is. The manual of Lua 5.1 does not document it, but it works.

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("THE (quick) fox"):find("%f[%a]%a+") --> 1, 3
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Iterating over matches

`gmatch` returns an iterator over all matches. It returns the captures, or the whole match when there are none:

```lua
local pairs_found = {}
for key, value in ("a=1, b=2, c=3"):gmatch("(%w+)=(%w+)") do
  pairs_found[#pairs_found + 1] = key .. ":" .. value
end
table.concat(pairs_found, " ") --> "a:1 b:2 c:3"

local fields = {}
for field in ("ada,alan,grace"):gmatch("[^,]+") do fields[#fields + 1] = field end
#fields --> 3
```

A pattern with `[^,]+` skips empty fields, so `"a,,b"` gives two items, not three.

## Replacing text

`gsub(pattern, replacement, max)` returns the new string and the number of replacements. The replacement can be a string, a table or a function. In a string, `%1` to `%9` insert captures, `%0` the whole match, and `%%` a percent sign:

```lua
("hello world"):gsub("o", "0") --> "hell0 w0rld", 2
("hello world"):gsub("(%w+) (%w+)", "%2 %1") --> "world hello", 1
("a,b,c"):gsub(",", ";", 1) --> "a;b,c", 1
("50"):gsub("%d+", "%0%%") --> "50%", 1
```

With a table, `gsub` looks up the first capture, or the whole match. With a function, it calls the function with the captures. If the table or the function returns `nil` or `false`, the match stays as it is:

```lua
("$name is $age"):gsub("%$(%w+)", {name = "ada", age = 36}) --> "ada is 36", 2
("a1b2"):gsub("%d", function(d) return d * 2 end) --> "a2b4", 2
("CamelCase"):gsub("%u", function(c) return "_" .. c:lower() end) --> "_camel_case", 2
("keep"):gsub("%a+", {other = "x"}) --> "keep", 1
```

## Patterns are not regular expressions

Lua patterns have no alternation (`a|b`), no repetition of groups (`(ab)+`) and no `{n,m}` counts. A `|` is an ordinary character:

```lua
("dog"):find("cat|dog") --> nil
("cat|dog"):find("cat|dog") --> 1, 7
```

For regular expressions, use [`@std.regex`](../std/text.md), which is PCRE2. For grammars, use [`@std.peg`](../std/text.md).

## Building a long string

Every `..` creates a fresh string and copies both sides. In a loop that costs time that grows with the square of the size. Collect the pieces in a table and join them once:

```lua
local lines = {}
for i = 1, 3 do
  lines[#lines + 1] = ("line %d"):format(i)
end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Next: [Errors](errors.md).

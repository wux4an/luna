---
title: Parse text
order: 200
---

# Parse text

Luna has four tools for matching text, and each suits a different job. Lua's string functions match simple patterns. [`@std.pattern`] matches file-name globs. [`@std.regex`] runs regular expressions with PCRE2. [`@std.peg`] builds parsers from rules. For data in a known format, [`@std.csv`] and [`@std.markdown`] parse whole documents. This guide shows each one with a short example.

## Match simple patterns with string functions

Lua's `string.match` and `string.gsub` read a simple pattern. A Lua pattern is not a regular expression: it has no alternatives, and `%` escapes its magic characters:

```lua
local key, value = ("timeout=30"):match("(%w+)=(%w+)")
key --> "timeout"
value --> "30"
```

Use Lua's functions for short, fixed shapes such as a key and a value. Use [`@std.regex`] for alternatives, optional parts and Unicode classes.

## Match file names with globs

[`pattern.match`] tells whether a path matches a glob. `*` matches any characters in one name, `**` matches any number of directories, and `{a,b}` matches either alternative:

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.lua", "src/lib/json.lua") --> true
pattern.match("*.{md,txt}", "notes.txt") --> true
pattern.match("*.lua", "docs/index.md") --> false
```

[`pattern.filter`] keeps the names of a list that match. The same glob rules apply to [`fs.glob`] and to [`@std.embed`].

## Find text with a regular expression

[`regex.test`] tells whether a pattern matches. [`regex.match`] returns the first match. Index `0` holds the whole match, the groups are at `1` and up, and a named group is also under its name:

```lua
local regex = require("@std.regex")

regex.test("\\d+", "order 66") --> true

local m = regex.match("(?<id>\\d+)-(\\d+)", "pages 10-12")
m[0] --> "10-12"
m.id --> "10"
m[2] --> "12"
```

[`regex.compile`] parses a pattern once and returns an object with the same methods. Keep the object when a program uses the pattern many times. [`regex.gsub`] replaces matches, and its replacement can be a function that receives each match:

```lua
local regex = require("@std.regex")

local digits = regex.compile("\\d+")
local result, count = digits:gsub("a1 b22 c333", function(m)
  return tostring(#m[0])
end)
result --> "a1 b2 c3"
count --> 3
```

## Build a parser from rules

[`@std.peg`] is LPeg, a library of parsing expressions. A rule is a value, and rules combine with `*` (in sequence), `+` (as a choice) and `^` (as a repetition). `peg.C` captures the text that a rule matches:

```lua
local peg = require("@std.peg")

local digits = peg.R("09") ^ 1
local pair = peg.C(digits) * "=" * peg.C(digits)

local key, value = pair:match("12=34")
key --> "12"
value --> "34"
```

## Read CSV

[`csv.decode`] returns the rows of a CSV text as lists. With `header = true`, the first row names the fields, and each row is a table with those names:

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode("name,city\nAna,Madrid\nBo,\"Porto, PT\"\n", { header = true }))
rows[1].name --> "Ana"
rows[2].city --> "Porto, PT"
```

[`csv.encode`] writes the reverse. It quotes a field that holds a comma, a quote or a line break.

## Read Markdown

[`markdown.to_html`] converts Markdown to HTML. [`markdown.parse`] returns a syntax tree, which you can change before you render it:

```lua
local markdown = require("@std.markdown")

markdown.to_html("# Title\n\nSome *text*.\n") --> "<h1>Title</h1>\n<p>Some <em>text</em>.</p>\n"
```

## What can go wrong

- A Lua pattern that you expected to work like a regular expression matches less than you want. Switch to [`@std.regex`].
- [`regex.match`] raises an error for an invalid pattern when you call the module function. Compile the pattern with [`regex.compile`] to check it first, and read the message.
- A quoted field that is not closed gives `nil`, a message and the code `invalid`. A quote inside a quoted field is written twice, as in `"say ""hi"""`.

## See also

- [Read configuration files](settings.md): the structured formats that luna reads.
- [Render text and HTML](templates.md): the other direction, from data to text.

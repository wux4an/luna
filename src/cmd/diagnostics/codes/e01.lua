-- E01xx: syntax errors, from Lua 5.1's lexer and parser (llex.c,
-- lparser.c, lcode.c). Explanations: what happened, why, an example and
-- its fix (internals/specs/luna-lint.md).
return {
  {
    code = "E0101",
    name = "unexpected-symbol",
    summary = "a symbol where the grammar allows none",
    explain = [===[
The parser met a token it cannot use at that point: a stray character, an
operator with nothing before it, or a statement that is really an
expression (Lua does not allow a bare expression as a statement).

```lua
local total = 1 +* 2
x == 3
```

Remove the stray token, or make the expression part of a statement:

```lua
local total = 1 * 2
local same = x == 3
```
]===],
  },
  {
    code = "E0102",
    name = "expected-token",
    summary = "a keyword or a symbol the grammar needs is missing",
    explain = [===[
The parser needed a specific token (`end`, `then`, `do`, `)`, `=`, `in`
or the end of the file) and found something else. When the missing token
closes a block, the message says where the block opened: the mistake is
often there, or between the two lines.

```lua
if ready then
    start()
-- 'end' expected (to close 'if' at line 1) near <eof>
```

Add the missing token at the end of the block:

```lua
if ready then
    start()
end
```
]===],
  },
  {
    code = "E0103",
    name = "unfinished-string",
    summary = "a quoted string that does not end on its line",
    explain = [===[
A string in quotes must end on the line where it starts: a newline (or
the end of the file) came before the closing quote.

```lua
print("hello)
```

Close the string, or use a long string for text over several lines:

```lua
print("hello")
local text = [==[
two
lines]==]
```
]===],
  },
  {
    code = "E0104",
    name = "unfinished-long-string",
    summary = "a long string or a long comment that never closes",
    explain = [===[
A long string (`[[ ... ]]`, `[==[ ... ]==]`) or a long comment
(`--[[ ... ]]`) needs its closing bracket with the same number of `=`;
the file ended first.

```lua
--[[ a comment
local x = 1
```

Close it with the same level it was opened with:

```lua
--[[ a comment ]]
local x = 1
```
]===],
  },
  {
    code = "E0105",
    name = "malformed-number",
    summary = "a number literal Lua cannot read",
    explain = [===[
A numeral is followed by letters or digits that do not belong to it, or
has two dots or a bad exponent.

```lua
local size = 3x
local pi = 3.14.15
```

Write one number, or separate the number from the name:

```lua
local size = 3 * x
local pi = 3.1415
```
]===],
  },
  {
    code = "E0106",
    name = "invalid-escape",
    summary = "an escape in a string that Lua 5.1 does not accept",
    explain = [===[
In Lua 5.1 a decimal escape `\ddd` must be at most 255, and a long
bracket must be `[` followed by `=` signs and another `[`. Newer escapes
such as `\x41` or `\u{41}` are not Lua 5.1 either.

```lua
local s = "\300"
```

Use a value up to 255, or write the bytes of the character:

```lua
local s = "\200"
local e = "\195\169" -- é in UTF-8
```
]===],
  },
  {
    code = "E0107",
    name = "ambiguous-call",
    summary = "a line that starts with `(` reads as a call of the previous line",
    explain = [===[
Lua 5.1 refuses a call whose arguments start on the next line, because
it cannot tell a call from two statements.

```lua
local f = g
(h or print)("hi")
```

End the previous statement with `;`, or keep the call on one line:

```lua
local f = g;
(h or print)("hi")
```
]===],
  },
  {
    code = "E0108",
    name = "vararg-outside-function",
    summary = "`...` used in a function that does not take `...`",
    explain = [===[
`...` is the variable arguments of the function that declares them. A
function without `...` among its parameters cannot use it (the main
chunk can: its `...` are the script's arguments).

```lua
local function sum(a, b)
    return select("#", ...)
end
```

Declare `...` in the parameters:

```lua
local function sum(...)
    return select("#", ...)
end
```
]===],
  },
  {
    code = "E0109",
    name = "break-outside-loop",
    summary = "`break` with no loop around it",
    explain = [===[
`break` leaves the innermost `while`, `repeat` or `for`; there is none
around this one (a function body starts a new scope: a `break` inside a
callback does not reach the loop that calls it).

```lua
if done then break end
```

Return from the function instead, or move the check into the loop:

```lua
for _, item in ipairs(items) do
    if done then break end
end
```
]===],
  },
  {
    code = "E0110",
    name = "too-many-locals",
    summary = "more than 200 local variables in one function",
    explain = [===[
Lua 5.1 allows at most 200 active locals per function (and 60 upvalues):
a generated or very long function went past it.

```lua
local a1, a2, a3 -- ... a201
```

Keep related values in a table, or split the function:

```lua
local values = {}
values[1] = 1
```
]===],
  },
  {
    code = "E0111",
    name = "too-many-upvalues",
    summary = "a function that uses more than 60 outer locals",
    explain = [===[
A Lua 5.1 function can capture at most 60 locals of the functions
around it.

```lua
local function f() return a1 + a2 --[[ ... ]] + a61 end
```

Group the outer values in a table and capture that one local:

```lua
local config = {a1 = 1, a2 = 2}
local function f() return config.a1 + config.a2 end
```
]===],
  },
  {
    code = "E0112",
    name = "too-complex",
    summary = "a function, expression or nesting past Lua's limits",
    explain = [===[
Lua's compiler has fixed limits: 200 levels of nesting, jumps of at most
131071 instructions, registers per function. A generated file or a huge
table constructor in one expression can reach them.

```lua
local t = {{{{{{ --[[ ... 200 levels ... ]] }}}}}}
```

Build the data in steps, or load it from a file at run time:

```lua
local t = {}
t.inner = {}
```
]===],
  },
  {
    code = "E0113",
    name = "version-syntax",
    summary = "syntax of a newer Lua than the runtime's (5.1)",
    explain = [===[
luna runs Lua 5.1: `goto` and labels, integer division `//`, bitwise
operators (`&`, `|`, `~`, `<<`, `>>`) and attributes (`<const>`,
`<close>`) are Lua 5.2–5.4.

```lua
local x <const> = 10
local half = x // 2
```

Write it the 5.1 way (`@std.bit` has the bitwise operations):

```lua
local x = 10
local half = math.floor(x / 2)
```
]===],
  },
  {
    code = "E0114",
    name = "template-error",
    summary = "a template @std.template cannot translate",
    explain = [===[
A template (`@std.template`, a `.lt` file) has a tag that is never closed
or a declaration without a type: it cannot become Lua, so it cannot be
compiled, and `luna lsp` checks nothing else in it until it is fixed.

```lua
-- page.lt
<h1><%= title </h1>
<%
---@param title
%>
```

Close every tag with `%>` and give each `---@param` and `---@helper` a
type:

```lua
-- page.lt
<h1><%= title %></h1>
<%
---@param title string
%>
```
]===],
  },
  {
    code = "E0199",
    name = "syntax-error",
    summary = "a syntax error no more specific code describes",
    explain = [===[
The parser refused the file with a message luna has no code for yet. The
message itself says what was wrong and where.

```lua
local = 1
```

Fix what the message points at; `luna lint` may say more.

```lua
local x = 1
```
]===],
  },
}

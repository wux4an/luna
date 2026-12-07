# luna's error, warning and lint codes

Generated from `src/cmd/diagnostics/codes/` (`luna run scripts/errors_md.lua > internals/errors.md`);
`luna --explain <code|name>` prints the same text. **E** is an error (luna stops), **W** a
warning luna gives on its own, **L** a lint of `luna lint` (its level comes from its group,
`Luna.toml`'s `[lint.levels]` and `-A`/`-W`/`-D`). A code never changes meaning.

- [General (files, processes)](#e00-general-files-processes): 2
- [Syntax (the Lua parser)](#e01-syntax-the-lua-parser): 15
- [Runtime errors](#e02-runtime-errors): 23
- [Modules](#e03-modules): 6
- [`luna build`](#e04-luna-build): 13
- [`@std.embed`](#e05-stdembed): 5
- [Projects (`Luna.toml`, `luna init`)](#e06-projects-lunatoml-luna-init): 12
- [The command line](#e07-the-command-line): 19
- [`luna test`](#e08-luna-test): 4
- [`luna fmt`](#e09-luna-fmt): 4
- [E10](#e10-e10): 8
- [E11](#e11-e11): 13
- [E12](#e12-e12): 15
- [E13](#e13-e13): 4
- [E14](#e14-e14): 4
- [E15](#e15-e15): 6
- [Lints: correctness (deny)](#l1-lints-correctness-deny): 19
- [Lints: suspicious (warn)](#l2-lints-suspicious-warn): 23
- [Lints: style (warn)](#l3-lints-style-warn): 11
- [Lints: complexity (warn)](#l4-lints-complexity-warn): 4
- [Lints: perf (warn)](#l5-lints-perf-warn): 2
- [Lints: pedantic (allow)](#l6-lints-pedantic-allow): 10
- [Lints: annotations (warn)](#l7-lints-annotations-warn): 11
- [Lints: doc (`luna doc`; per lint)](#l8-lints-doc-luna-doc-per-lint): 10
- [Warnings: modules](#w03-warnings-modules): 1
- [Warnings: `luna build`](#w04-warnings-luna-build): 1
- [Warnings: `luna fmt`](#w09-warnings-luna-fmt): 2
- [W11](#w11-w11): 2
- [W12](#w12-w12): 1
- [W13](#w13-w13): 2

## E00 General (files, processes)

### E0001 file-system

*luna could not read or write a file it needs*

A file or a directory luna works with could not be read, written,
created or renamed: a missing directory, a permission, a full disk. The
message names the path and the system's reason.

```lua
-- luna build -o /root/app main.lua
-- error[E0001]: /root/.app.luna-123: permission denied
```

Fix the path or its permissions, or write somewhere else:

```lua
-- luna build -o dist/app main.lua
```

### E0002 process-failed

*luna could not start a process it needs*

luna starts itself again for some work (`luna run --watch` runs the
program in a child, `luna test` one child per file); starting it failed:
too many processes, no memory, an executable that moved.

```lua
-- luna run --watch app.lua   (with the process limit reached)
```

Free resources (or raise the limit) and run it again:

```lua
-- ulimit -u 4096
```

## E01 Syntax (the Lua parser)

### E0101 unexpected-symbol

*a symbol where the grammar allows none*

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

### E0102 expected-token

*a keyword or a symbol the grammar needs is missing*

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

### E0103 unfinished-string

*a quoted string that does not end on its line*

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

### E0104 unfinished-long-string

*a long string or a long comment that never closes*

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

### E0105 malformed-number

*a number literal Lua cannot read*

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

### E0106 invalid-escape

*an escape in a string that Lua 5.1 does not accept*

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

### E0107 ambiguous-call

*a line that starts with `(` reads as a call of the previous line*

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

### E0108 vararg-outside-function

*`...` used in a function that does not take `...`*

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

### E0109 break-outside-loop

*`break` with no loop around it*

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

### E0110 too-many-locals

*more than 200 local variables in one function*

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

### E0111 too-many-upvalues

*a function that uses more than 60 outer locals*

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

### E0112 too-complex

*a function, expression or nesting past Lua's limits*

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

### E0113 version-syntax

*syntax of a newer Lua than the runtime's (5.1)*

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

### E0114 template-error

*a template @std.template cannot translate*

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

### E0199 syntax-error

*a syntax error no more specific code describes*

The parser refused the file with a message luna has no code for yet. The
message itself says what was wrong and where.

```lua
local = 1
```

Fix what the message points at; `luna lint` may say more.

```lua
local x = 1
```

## E02 Runtime errors

### E0201 call-nil

*a call of a variable that holds nil*

The program called a global, local or upvalue whose value is `nil`: a
misspelled name, a function defined later than it is called, or a module
that returned nothing.

```lua
prnit("hello")
```

Call the name that exists, or define the function before the call:

```lua
print("hello")
```

### E0202 call-non-function

*a call of a value that is not a function*

A number, a string, a table without `__call` or a boolean was called as a
function, often a variable that shadows a function of the same name.

```lua
local print = 1
print("hello")
```

Rename the variable, or call the function it was meant to be:

```lua
local count = 1
print("hello", count)
```

### E0203 index-nil

*a field read or written on nil*

`a.b` or `a[b]` was used while `a` was `nil`: a missing field one level
up, a function that returned nothing, a misspelled name.

```lua
local config = {}
print(config.server.port)
```

Check the value before going deeper, or give it a default:

```lua
local server = config.server or {}
print(server.port)
```

### E0204 call-nil-field

*a call of a field or method that does not exist*

`t.f()` or `t:f()` was called but `t` has no `f`: a misspelled function
name (`fs.raed`), a method of another type, a module that does not export
it. `luna lint` finds most of these before the program runs.

```lua
local fs = require("@std.fs")
local text = fs.raed("notes.txt")
```

Use the name the module exports:

```lua
local text = fs.read("notes.txt")
```

### E0205 arithmetic-on-nil

*arithmetic with a value that is nil*

`+`, `-`, `*`, `/`, `%`, `^` or unary `-` got `nil`: a missing field, a
variable never set, a function that returned nothing.

```lua
local totals = {}
totals.apples = totals.apples + 1
```

Start from a value:

```lua
totals.apples = (totals.apples or 0) + 1
```

### E0206 arithmetic-on-non-number

*arithmetic with a table, a boolean or a string that is no number*

Arithmetic works on numbers, and on strings that read as numbers
(`"10" + 1` is 11). A table without the metamethod, a boolean or a string
like `"ten"` cannot take part.

```lua
local n = "ten" + 1
```

Convert first, and handle what is not a number:

```lua
local n = (tonumber(input) or 0) + 1
```

### E0207 concat-non-string

*`..` with nil, a table or a boolean*

`..` joins strings and numbers. `nil`, a boolean or a table (without
`__concat`) cannot be joined.

```lua
local name
print("hello " .. name)
```

Convert with `tostring`, or give a default:

```lua
print("hello " .. tostring(name or "world"))
```

### E0208 compare-types

*`<`, `<=`, `>` or `>=` between values of different types*

Order comparisons need two numbers or two strings (or tables with
`__lt`/`__le`). A number compared with a string, or anything with `nil`,
is an error.

```lua
if input > 10 then end -- input is "12", a string
```

Convert one side:

```lua
if tonumber(input) > 10 then end
```

### E0209 table-index-nil

*a table key that is nil or NaN*

A table cannot have `nil` or NaN as a key: `t[nil] = v` raises (reading
`t[nil]` gives nil).

```lua
local counts = {}
counts[word] = 1 -- word is nil
```

Skip the missing key:

```lua
if word ~= nil then counts[word] = 1 end
```

### E0210 bad-argument

*a function got an argument of the wrong type or value*

A library function checked its argument and refused it: the message
names the argument's position, the function, what it expected and what it
got.

```lua
table.insert(nil, 1)
-- bad argument #1 to 'insert' (table expected, got nil)
```

Pass what the function expects:

```lua
local list = {}
table.insert(list, 1)
```

### E0211 stack-overflow

*too many calls inside one another*

A function called itself (or a cycle of functions called each other)
without end, or recursion went deeper than Lua's stack allows.

```lua
local function count(n) return count(n + 1) end
count(1)
```

Give the recursion an end, or use a loop:

```lua
local function count(n) if n > 10 then return n end return count(n + 1) end
```

### E0212 yield-across-c

*a coroutine yielded through a C function or a metamethod*

Lua 5.1 cannot suspend a coroutine while a C function or a metamethod is
on its stack (a `table.sort` comparator, an `__index` function, a
`gsub` callback). luna lets waits pass through `pcall`, but not those.

```lua
table.sort(list, function(a, b) coroutine.yield() return a < b end)
```

Do the waiting before or after, outside the callback:

```lua
local keys = fetch_all()
table.sort(keys)
```

### E0213 assertion-failed

*`assert` got a false value without a message*

`assert(v)` raises when `v` is `nil` or `false`. With functions that
return `nil, message`, `assert(f())` raises that message; without one the
text is "assertion failed!".

```lua
assert(#items > 0)
```

Give `assert` a message that says what was expected:

```lua
assert(#items > 0, "at least one item expected")
```

### E0214 bad-pattern

*a malformed Lua pattern*

A pattern given to `string.find`, `match`, `gmatch` or `gsub` is not
valid: a `%` at the end, a `[` set that never closes, an unbalanced
capture, `%b` or `%f` without their arguments.

```lua
("a.b"):find("[.")
```

Close the set, or search plainly:

```lua
("a.b"):find(".", 1, true)
```

### E0215 bad-format

*a `string.format` directive Lua does not know*

`string.format` takes `%d %i %u %c %x %X %o %e %E %f %g %G %q %s %%` with
flags, width and precision; another letter, or a width over 99, is an
error.

```lua
string.format("%y", 1)
```

Use a directive Lua has:

```lua
string.format("%d", 1)
```

### E0216 closed-file

*a file used after it was closed*

A file handle was read, written or closed again after `close`.

```lua
local f = io.open("a.txt")
f:close()
print(f:read("*a"))
```

Read before closing (with `@std.fs`, `fs.read` does both):

```lua
local text = require("@std.fs").read("a.txt")
```

### E0217 out-of-memory

*the program ran out of memory*

An allocation failed: a string or a table grew without end, often by
appending in a loop that never stops.

```lua
local s = ""
while true do s = s .. "x" end
```

Bound the loop, and build big strings in a table:

```lua
local parts = {}
for i = 1, 1000 do parts[i] = "x" end
local s = table.concat(parts)
```

### E0218 dead-coroutine

*a coroutine resumed after it ended*

`coroutine.resume` was called on a coroutine that already returned or
failed.

```lua
local co = coroutine.create(function() end)
coroutine.resume(co)
assert(coroutine.resume(co))
```

Check its status first:

```lua
if coroutine.status(co) ~= "dead" then coroutine.resume(co) end
```

### E0219 for-not-number

*a numeric `for` whose start, limit or step is no number*

`for i = a, b, c` needs numbers (or strings that read as numbers) for its
three values.

```lua
for i = 1, list do end -- list is a table
```

Use the length, or `ipairs`:

```lua
for i = 1, #list do end
```

### E0220 wait-in-for-iterator

*an @std.async wait inside a generic `for`'s iterator, in a task*

Lua 5.1 calls a generic `for`'s iterator through a C call, so a task
cannot wait there: `for line in conn:lines()` inside `async.spawn` raises.
In the main code it works (luna pumps the loop).

```lua
async.spawn(function()
    for line in conn:lines() do print(line) end
end)
```

Call the reading function by hand:

```lua
async.spawn(function()
    while true do
        local line = conn:read_line()
        if not line then break end
        print(line)
    end
end)
```

### E0221 int64-compare

*an @std.int64 compared with a number by `<`*

Lua 5.1 never compares a userdata with a number: `x < 10` raises when `x`
is an int64 (from @std.int64, SQLite rowids, JSON integers past 2^53).

```lua
local int64 = require("@std.int64")
local n = int64("9007199254740993")
if n < 10 then end
```

Use its methods, or make both sides int64:

```lua
if n:lt(10) then end
if n < int64(10) then end
```

### E0222 index-non-table

*a field of a number, a boolean or a function*

`a.b` was used on a value that has no fields: a number, a boolean, a
function. (Strings have the methods of `string`.)

```lua
local count = 3
print(count.value)
```

Index the table you meant:

```lua
local stats = {count = 3}
print(stats.count)
```

### E0299 error-raised

*an error the program raised itself (`error(...)`)*

The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.

```lua
error("no configuration file")
```

Handle the case before raising, or return `nil, message` to the caller:

```lua
local function load()
    local text, err = fs.read("config.toml")
    if not text then return nil, err end
    return text
end
```

## E03 Modules

### E0301 module-not-found

*a required module is in none of the places luna looks*

`require("name")` looks next to the entry (`<entry dir>/name.lua`) and in
its `lib/` (`lib/name.lua`); dots are directories (`a.b` is `a/b.lua`).
Nothing else is searched: no system paths, no C modules, so a program
finds the same modules in `luna run` and in its binary.

```lua
local util = require("utils") -- the file is lib/util.lua
```

Require the module by the name of its file:

```lua
local util = require("util")
```

### E0302 unknown-std-module

*`@std.x` names no module of the standard library*

The standard library's modules are `@std.<name>` (`std.<name>` is an
alias). The name is misspelled, or the module does not exist.

```lua
local json = require("@std.jsn")
```

Use the module's name (the message suggests the closest one):

```lua
local json = require("@std.json")
```

### E0303 std-internal-module

*a program requires an internal part of `@std`*

`@std.<x>.native` and `@std.<x>.internal.<y>` are parts of a module, for
`@std`'s own code: their names and contents change without notice.

```lua
local core = require("@std.fs.native")
```

Use the module's public API:

```lua
local fs = require("@std.fs")
```

### E0304 luna-only-module

*a `luna.*` module in a program that is built*

`luna.internal` and `luna.cmd.*` exist inside luna (for testing luna's
own pipeline with `luna run`); they never go into a binary and are not
an API.

```lua
local internal = require("luna.internal")
```

Use `@std` instead (files: `@std.fs`; processes: `@std.process`):

```lua
local fs = require("@std.fs")
```

### E0305 module-load-loop

*a module required itself, directly or through others*

Lua found a module that was still loading: `a` requires `b`, which
requires `a` before `a` returned.

```lua
-- a.lua
local b = require("b")
-- b.lua
local a = require("a")
```

Move what both need into a third module, or require lazily inside the
function that needs it:

```lua
-- b.lua
local function f() return require("a").value end
```

### E0306 unreadable-module

*a module's file exists but cannot be read*

luna found the file of a module (or of the entry) but could not read it:
a permission, or a directory where a file was expected.

```lua
-- chmod 000 lib/util.lua
local util = require("util")
```

Make the file readable:

```lua
-- chmod 644 lib/util.lua
```

## E04 `luna build`

### E0401 invalid-target

*a `--target` luna does not know*

A target is `os/arch` (`linux/amd64`, `linux/arm64`, `linux/rv64`), an
architecture alone (`arm64`), or a triple
(`aarch64-unknown-linux-musl`). Linux targets use musl.

```lua
-- luna build -t linux/x64 app.lua
```

Use a known name (`amd64` is `x86_64`):

```lua
-- luna build -t linux/amd64 app.lua
```

### E0402 target-not-installed

*the target's bundle (its libc and libc++) is not installed*

Building for a target needs its bundle in `lib/luna/targets/<triple>/`:
the C library, libc++ and Clang's settings for it. A luna built from
source installs the host's; others are installed on request.

```lua
-- luna build -t linux/rv64 app.lua
```

Install it (in a luna checkout), then build again:

```lua
-- xmake bundle riscv64
```

### E0403 unsupported-target

*a target luna knows but cannot build for yet*

FreeBSD and WebAssembly are planned (Linux, Windows and macOS are built).
Targets whose Lua bytecode format differs from the host's (32-bit,
big-endian) cannot take the bytecode luna compiles on the host.

```lua
-- luna build -t freebsd/amd64 app.lua
```

Build for a target luna has:

```lua
-- luna build -t linux/amd64 app.lua
```

### E0404 compile-failed

*compiling the runtime or a native @std module failed*

luna compiles its runtime and the native `@std` modules a program uses
per target, and caches them. A failure here is luna's own (a broken
install, a damaged cache), not the program's: the compiler's message is
printed above.

```lua
-- luna build app.lua   (with a damaged lib/luna/std/)
```

Clear the cache and build again; if it persists, reinstall luna:

```lua
-- rm -rf ~/.cache/luna && luna build app.lua
```

### E0405 link-failed

*linking the binary failed*

The last step, linking the program with its runtime and modules, failed;
the linker's message is printed above. A missing target bundle or a
damaged cache are the usual causes.

```lua
-- luna build app.lua
```

Clear the cache and build again:

```lua
-- rm -rf ~/.cache/luna && luna build app.lua
```

### E0406 no-cache-dir

*no directory for luna's build cache*

`luna build` keeps compiled objects in `$LUNA_CACHE_DIR`, else
`$XDG_CACHE_HOME/luna`, else `~/.cache/luna`; none of them is set (an
empty environment).

```lua
-- env -i luna build app.lua
```

Set one of them:

```lua
-- LUNA_CACHE_DIR=/tmp/luna-cache luna build app.lua
```

### E0407 output-over-input

*the binary would overwrite the program's source*

The output path is the input file itself, usually `-o app.lua`.

```lua
-- luna build app.lua -o app.lua
```

Choose another output:

```lua
-- luna build app.lua -o app
```

### E0408 one-output-many-targets

*`-o` with more than one target*

`-o` names one file; with several targets each binary is
`<name>-<os>-<arch>` next to the default output.

```lua
-- luna build -t linux/amd64 -t linux/arm64 -o app main.lua
```

Leave out `-o`, or build one target at a time:

```lua
-- luna build -t linux/amd64 -t linux/arm64 main.lua
```

### E0409 native-module-missing

*a native @std module's sources are not installed*

`luna build` compiles the native `@std` modules from
`lib/luna/std/<name>/`; that directory is missing: a broken or partial
install.

```lua
-- luna build app.lua   (lib/luna/std/json/ removed)
```

Rebuild or reinstall luna (in a checkout: `xmake`):

```lua
-- xmake
```

### E0410 runtime-missing

*the runtime's sources are not installed*

`lib/luna/runtime/` holds the Lua VM and the runtime every binary is
built with; it is missing from this install.

```lua
-- luna build app.lua   (lib/luna/runtime/ removed)
```

Rebuild or reinstall luna:

```lua
-- xmake
```

### E0411 bad-build-conf

*a native module's build.conf is wrong*

A native module's `build.conf` (`define`, `include`, `source` lines)
names something wrong: an unknown directive, a bad define, a path out of
the module, a missing file. It is luna's own module: a broken install or
a module being written.

```lua
-- build.conf: sourc deps/lib/a.c
```

Fix the line:

```lua
-- build.conf: source deps/lib/a.c
```

### E0412 lint-errors

*the program has error-level lints: luna build stops*

Before compiling, `luna build` lints the program (the entry and the
modules it requires). A lint at the error level (`correctness`, or one
raised to `deny`) is a bug the binary would carry: a global nobody
defines, a misspelled field, an argument of the wrong type. They are
printed above the error.

```lua
local fs = require("@std.fs")
print(fs.raed("notes.txt")) -- L1002 undefined-field
```

Fix them, or lower their level in `Luna.toml`'s `[lint.levels]`. To
build anyway: `luna build --no-lint` (or `LUNA_LINT=off`).

```lua
print(fs.read("notes.txt"))
```

### E0413 module-unsupported-on-target

*the program uses an @std module its target's system cannot run yet*

Some native `@std` modules need what a system does not give them yet: the
event loop of `@std.async` is epoll's, which only Linux has until the host
ports of macOS and Windows. `luna build` refuses a program that requires one
of them for such a target, with the reason, instead of making a binary that
fails when it runs. The list is in `internals/specs/release-pipeline.md`.

```lua
-- luna build -t macos/arm64 app.lua   (app.lua requires @std.async)
```

Build for Linux, or leave that module out of the program:

```lua
-- luna build -t linux/arm64 app.lua
```

## E05 `@std.embed`

### E0501 embed-invalid-pattern

*an `embed.files` pattern that is not valid*

`embed.files` takes glob patterns (`*`, `**`, `?`, `[...]`, `{a,b}`); a
set or a brace left open is not one.

```lua
local embed = require("@std.embed")
local pages = embed.files("pages/[*.html")
```

Close it:

```lua
local pages = embed.files("pages/*.html")
```

### E0502 embed-file-many

*`embed.file` matched more than one file*

`embed.file` embeds one file: its pattern must match exactly one.

```lua
local schema = embed.file("schemas/*.sql")
```

Name the file, or use `embed.files` for several:

```lua
local schema = embed.file("schemas/init.sql")
local all = embed.files("schemas/*.sql")
```

### E0503 embed-bad-path

*an embedded file whose path has a character luna cannot embed*

Embedded files are written into the binary's C source by path: a path
with a quote, a backslash or a newline cannot be.

```lua
local f = embed.file('data/"odd".txt')
```

Rename the file:

```lua
local f = embed.file("data/odd.txt")
```

### E0504 embed-failed

*a file to embed could not be found or read*

A pattern given to `embed.file`/`embed.files` matched nothing, or a
matched file could not be read; paths are relative to the file that
declares them.

```lua
local logo = embed.file("img/logo.png") -- the file is assets/logo.png
```

Point at the file from the declaring file's directory:

```lua
local logo = embed.file("assets/logo.png")
```

### E0505 embed-not-literal

*an @std.embed call `luna build` cannot read*

`luna build` reads `embed.file`/`embed.files` calls in the bytecode: their
patterns must be literal strings, on a literal `require("@std.embed")`
(a local, an upvalue or the chained call). A pattern built at run time
cannot be embedded.

```lua
local embed = require("@std.embed")
local page = embed.file("pages/" .. name .. ".html")
```

Embed the whole set with a literal pattern, then pick at run time:

```lua
local pages = embed.files("pages/*.html")
local page = pages["pages/" .. name .. ".html"]
```

## E06 Projects (`Luna.toml`, `luna init`)

### E0601 toml-syntax

*Luna.toml is not valid TOML*

`Luna.toml` must be TOML: `key = value` lines under `[table]` headers,
strings in quotes, arrays in brackets. The message gives the line.

```lua
-- [package]
-- name = hello
```

Quote strings:

```lua
-- [package]
-- name = "hello"
```

### E0602 unknown-key

*a table or a key Luna.toml does not have*

`Luna.toml` is strict: `[package]` (`name`, `version`, `description`),
`[build]` (`entry`, `output`, `optimize`, `targets`), `[test]`
(`paths`, `timeout`, `jobs`), `[lint]`, `[fmt]`, `[doc]` and the tasks
under `[tasks]`, where each task has `desc`, `script`, `luna`, `depends`
and `env`. Anything else is an error, so a typo never goes unnoticed.

```lua
-- [build]
-- targe = ["linux/arm64"]
```

Use the key's name:

```lua
-- [build]
-- targets = ["linux/arm64"]
```

### E0603 invalid-value

*a Luna.toml value of the wrong type or out of range*

Each key takes one kind of value: `optimize` is `speed`, `size` or
`debug`; `targets` and `paths` are arrays of strings; `timeout` and
`jobs` whole numbers of 0 or more.

```lua
-- [test]
-- timeout = "10s"
```

Give the value its kind:

```lua
-- [test]
-- timeout = 10
```

### E0604 invalid-name

*a package name that is not `[a-z][a-z0-9_-]*`*

A package's name starts with a lowercase letter and holds lowercase
letters, digits, `_` and `-`, at most 64 characters: it names the
binary and, later, the package others depend on.

```lua
-- luna init "My App"
```

Choose a name that fits (`--name` when the directory's does not):

```lua
-- luna init "My App" --name my-app
```

### E0605 invalid-version

*a version that is not MAJOR.MINOR.PATCH*

`version` is a semantic version: three numbers, and optionally a
pre-release or build part (`1.0.0-beta.1`, `1.0.0+build.5`).

```lua
-- version = "1.0"
```

Write all three numbers:

```lua
-- version = "1.0.0"
```

### E0606 path-outside

*a Luna.toml path that leaves the project*

`entry`, `output` and the test `paths` are relative to the project's
root and stay inside it: no absolute paths, no `.` or `..` components.

```lua
-- [build]
-- output = "../dist"
```

Keep it inside the project:

```lua
-- [build]
-- output = "dist"
```

### E0607 no-project

*no file was given and there is no Luna.toml here or above*

`luna run`, `luna build` and `luna test` without a file use the project:
the nearest `Luna.toml` from the current directory up. There is none.

```lua
-- cd /tmp && luna build
```

Pass a file, or create a project:

```lua
-- luna build app.lua
-- luna init hello && cd hello && luna build
```

### E0608 already-a-project

*`luna init` where a project already is*

`luna init` never creates a project inside another: the directory has a
`Luna.toml`, or one of its parents has.

```lua
-- cd my-project/src && luna init tools
```

Create it elsewhere, or add the code to the existing project:

```lua
-- cd ~/code && luna init tools
```

### E0609 files-exist

*`luna init` would overwrite files*

`luna init` never overwrites a file: some of the files it creates
(`Luna.toml`, `src/main.lua`, `README.md`…) already exist, and nothing
was written.

```lua
-- luna init .   (in a directory that has a README.md)
```

Move or rename them, or create the project in a new directory:

```lua
-- luna init hello
```

### E0610 not-a-directory

*`luna init` given a file where a directory belongs*

`luna init <dir>` creates the project in `<dir>`: that path is a file.

```lua
-- luna init notes.txt
```

Name a directory (it is created when missing):

```lua
-- luna init notes
```

### E0611 path-not-found

*a path given to luna does not exist*

A file or a directory named on the command line (`luna test <path>`) is
not there.

```lua
-- luna test test/
```

Check the path (tests usually live in `tests/`):

```lua
-- luna test tests/
```

### E0612 lint-needs-project

*luna lint without paths, outside a project*

`luna lint` with no paths checks the project, which is found by its
`Luna.toml` here or in a directory above. Outside a project it works
only on the files and directories named.

```lua
-- luna lint   (in a directory with no Luna.toml above it)
```

Name what to check, or create a project with `luna init`:

```lua
-- luna lint src/ main.lua
```

## E07 The command line

### E0701 unknown-flag

*a flag the command does not have*

The command has no such flag; the message suggests the closest one, and
`--help` lists them all.

```lua
-- luna build --optimise size app.lua
```

Use the flag's name:

```lua
-- luna build --optimize size app.lua
```

### E0702 unknown-command

*a command luna does not have*

`luna` has no such command; the message suggests the closest one, and
`luna --help` lists them all.

```lua
-- luna bulid app.lua
```

```lua
-- luna build app.lua
```

### E0703 missing-argument

*a command's argument is missing*

The command needs an argument that was not given (the usage line shows
`<name>` for required ones).

```lua
-- luna --explain
```

```lua
-- luna --explain E0703
```

### E0704 missing-value

*a flag that takes a value was given none*

A flag like `-o <path>` or `--target <target>` needs a value after it
(or after `=`).

```lua
-- luna build app.lua -o
```

```lua
-- luna build app.lua -o dist/app
```

### E0705 invalid-flag-value

*a flag or an argument with a value of the wrong kind*

The value does not fit: a number where a number is expected, one of the
listed choices, an existing file.

```lua
-- luna test -j many
```

```lua
-- luna test -j 4
```

### E0706 flags-conflict

*flags that cannot go together, or one that needs another*

Some flags exclude each other (`--bench` and `--watch` of `luna test`),
and some need another (`--clear` only means something with `--watch`).

```lua
-- luna run --clear app.lua
```

```lua
-- luna run --watch --clear app.lua
```

### E0707 missing-flag

*a required flag was not given*

The command needs this flag (from the command line, the environment or a
config file, as its help says).

```lua
-- tool deploy
```

```lua
-- tool deploy --env production
```

### E0708 unexpected-argument

*more arguments than the command takes*

The command took all its arguments and one is left over: often a value
meant for a flag, or a path with a space that needs quotes.

```lua
-- luna init my app
```

```lua
-- luna init "my app" --name my-app
```

### E0709 config-file

*a configuration file a program reads is wrong*

A program built with @std.cli can read its flags from a config file
(TOML or JSON); this one has a syntax error or an unknown key, named in
the message.

```lua
-- tool --config tool.toml   (with a key `prot = 80`)
```

Fix the file (keys are the flags' names):

```lua
-- port = 80
```

### E0710 missing-command

*a group of commands was run without one*

The name is a group: it needs one of its commands, listed after the
message.

```lua
-- tool remote
```

```lua
-- tool remote add origin
```

### E0711 unknown-doc-name

*luna doc was asked for a name that nothing documents*

`luna doc <name>` looks the name up in the project's modules, then in
@std (which is always written `@std.fs.read`): a module (`greet`), a
function or value of one (`greet.hello`), a type (`User`) or a method
(`User:greeting`). Nothing has that name; the message names the nearest
one when there is one.

```lua
-- luna doc greet.helo
```

Ask for the name as `require` gives it, or as it is written in the code:

```lua
-- luna doc greet.hello
```

### E0712 doc-needs-project

*luna doc --check or --fix outside a project*

The doctests run in a project, as `luna test` runs its tests: the
examples `require` the project's modules. There is no `Luna.toml` in
this directory or above it.

```lua
-- cd /tmp && luna doc --check
```

Run it in the project, or create one with `luna init`:

```lua
-- cd greeter && luna doc --check
```

### E0713 doc-serve-no-port

*luna doc --serve found no free port to listen on*

`luna doc --serve` listens on `localhost`, on `--port` (4242 by default)
or the next free one of the 20 after it; every one of them is taken, or
listening was refused.

```lua
-- luna doc --serve --port 8000
```

Stop what holds those ports, or start from another one:

```lua
-- luna doc --serve --port 9000
```

### E0714 orphan-translation

*a translated guide whose original does not exist*

A guide `<name>.<lang>.md` (`docs/start/hello.es.md`) is the translation
of `<name>.md`, where `<lang>` is one of luna's languages (`en`, `es`,
`pt`, `fr`, `it`, `ro`, `ca`). Without the original there is nothing to
translate, and the site would have no page for it. A translation into
the site's own language (`[doc] language`) is an error too: the
originals are written in that language.

```lua
-- docs/start/hello.es.md   (and no docs/start/hello.md)
```

Write the original first, then its translation next to it. A file such
as `v1.2.md` is no translation: `2` is not a language.

```lua
-- docs/start/hello.md
-- docs/start/hello.es.md
```

### E0715 doc-name-needs-project

*luna doc was asked for a project's docs where there is no project*

A name (`greet.hello`), `luna doc` alone, `--serve`, `--format`,
`--coverage` and `--annotate` document the project, and there is no
`Luna.toml` in this directory or above it. luna stops at once, before it
starts LuaLS.

```lua
-- cd /tmp && luna doc greet.hello
```

Run it in the project (or create one with `luna init`). Three things work
anywhere because they are luna's own or name their files: Lua files
(`luna doc ./hello.lua`), `@std` (and its names, `@std.fs.read`).

```lua
-- cd greeter && luna doc greet.hello
-- luna doc ./hello.lua
-- luna doc @std.fs.read
```

### E0716 doc-missing-file

*luna doc was given a Lua file that does not exist*

An argument that ends in `.lua`, or that is an existing file, is a file
to document. This one is no file: it does not exist, or it is a
directory. The message names it.

```lua
-- luna doc ./helo.lua
```

Give the path as it is, from the current directory:

```lua
-- luna doc ./hello.lua
```

### E0717 doc-bad-arguments

*luna doc was given arguments that cannot go together*

`luna doc` takes Lua files (any number, in one project or none), or one
name: `greet.hello`, `@std` or `@std.fs.read`. Files and a name
together, or two names, say nothing luna can answer. Files must also
belong to one project (the first file's) or, outside any, share a
directory other than `/`.

```lua
-- luna doc greet.hello ./hello.lua
-- luna doc greet.hello fs.read
```

Ask for one thing at a time:

```lua
-- luna doc greet.hello
-- luna doc ./hello.lua ./bye.lua
```

### E0718 doc-std-terminal-only

*luna doc @std was asked to write or serve a site*

`luna doc @std` answers in the terminal and writes nothing: it lists
the modules of the standard library, and `luna doc @std.fs.read` shows
one name. `-o` (a directory) and `--serve` ask for a site of @std, which
luna no longer builds on request. `--format md` and `--format json` still
work with `@std`, and write to the standard output.

```lua
-- luna doc @std -o out
-- luna doc @std --serve
```

Ask in the terminal, or read the whole documentation of luna, @std's
reference included, in a browser:

```lua
-- luna doc @std
-- luna doc @std.fs.read
-- luna --tour
```

### E0719 tour-not-installed

*luna --tour found no documentation installed next to luna*

`luna --tour` serves the documentation that the build of luna writes in
`lib/luna/docs/` (luna's guides and the reference of @std, as a site).
That directory is missing, so this luna was built or copied without it.

```lua
-- luna --tour
```

In luna's repository, build it (`xmake` generates the documentation after
LuaLS), or install a luna that ships `lib/luna/docs/`:

```lua
-- xmake
-- luna --tour
```

## E08 `luna test`

### E0801 test-failed

*a test's assertion failed or the test raised*

A test (`test("name", fn)`) failed: an assertion (`test.eq`, `test.ok`…)
did not hold, or the function raised. The summary names the file and the
test; the message says what was expected and what came.

```lua
test("adds", function() test.eq(add(1, 2), 4) end)
```

Fix the code or the expectation:

```lua
test("adds", function() test.eq(add(1, 2), 3) end)
```

### E0802 test-file-crashed

*a test file's process ended with an error or a signal*

Each test file runs in a process of its own; this one ended with an exit
code other than 0 or was killed by a signal (an `os.exit(1)` in the
code under test, a crash of a native module), after reporting.

```lua
test("exits", function() os.exit(3) end)
```

Do not exit from code under test; return an error instead:

```lua
test("fails cleanly", function() test.eq(run(), nil) end)
```

### E0803 test-timed-out

*a test file ran past its time limit*

A file is killed after `--timeout` seconds (`[test] timeout`, 60 by
default): a loop that never ends, a wait nothing wakes, a network call
that hangs.

```lua
test("waits", function() while true do end end)
```

Bound the waits, or give slow files more time:

```lua
-- luna test --timeout 300
```

### E0804 test-no-report

*a test file's process ended before reporting its results*

The file's process ended before `luna test` got its counts: a syntax
error, an error outside any test, `os.exit` at the top level, a crash.
Its output, printed above, says why.

```lua
local x = require("missing_module")
test("never runs", function() end)
```

Fix what the output shows, then run the file alone:

```lua
-- luna test tests/that_test.lua
```

## E09 `luna fmt`

### E0901 unformattable

*luna fmt cannot read a file: it does not parse*

The formatter reads the code before it writes it again: a file with a
syntax error is left as it is (the other files are formatted). `luna run`
or `luna lint` names the error.

```lua
local x = = 1
```

```lua
local x = 1
```

### E0902 format-breaks-code

*formatted, the file would not compile or would do something else: it is left as it was*

luna compiles the file and the formatted text and compares what they do
(their bytecode, line numbers aside) before it writes anything; here they
differ, so the file is untouched. An option can cause it
(`space_around_math_operator = false` would turn `a - -b` into the
comment `a --b`), or the formatter can get a case wrong (spaces at the
end of a line inside a `[[long string]]`). Change the option or the
code, or keep the file out with `[fmt] exclude`.

```lua
-- Luna.toml: [fmt] space_around_math_operator = false
local d = a - -b
```

```lua
local d = a - (-b)
```

### E0903 format-unstable

*formatting the file again kept changing it: the file is left as it was*

luna formats a file until the text stops changing (one pass of the
formatter is not always enough); this file did not settle in 10 passes,
so it is untouched. Report it, with the file; meanwhile `[fmt] exclude`
keeps the file out.

```lua
-- the file stays as written
```

```toml
[fmt]
exclude = ["src/odd.lua"]
```

### E0904 fmt-needs-project

*luna fmt without paths, outside a project*

`luna fmt` with no paths formats the project, which is found by its
`Luna.toml` here or in a directory above. Outside a project it works
only on what is named: files, directories or `-` for stdin.

```lua
-- luna fmt   (in a directory with no Luna.toml above it)
```

Name what to format, or create a project with `luna init`:

```lua
-- luna fmt src/ main.lua
```

## E10 

### E1001 unknown-task

*`luna task` was given a name that is not a task*

`luna task <name>` runs a `[tasks.<name>]` of the project's `Luna.toml`.
The message suggests the closest names; `luna task` alone lists them.

```lua
-- luna task tset
```

```lua
-- luna task test
```

### E1002 task-cycle

*tasks that depend on each other in a circle*

A task runs after the tasks in its `depends`, so a task cannot, through
any chain of `depends`, wait for itself. The message gives the whole
circle. It is found when `Luna.toml` is loaded, before anything runs.

The same happens at run time when a task starts `luna task` again (a
`luna = ["task", ...]` task, or a script that runs it) and the new run
would reach a task that is already running: `luna task` refuses it, with
the path of the tasks that are running, instead of starting forever.

```lua
-- [tasks.a]
-- depends = ["b"]
-- [tasks.b]
-- depends = ["a"]
```

Break the circle: move what they share to a task of its own.

```lua
-- [tasks.shared]
-- luna = ["fmt"]
-- [tasks.a]
-- depends = ["shared"]
-- [tasks.b]
-- depends = ["shared"]
```

### E1003 task-unknown-depends

*a task depends on a name that is not a task*

Each name in `depends` must be a `[tasks.<name>]` of the same
`Luna.toml`. A typo is found when the file is loaded, not when the task
runs.

```lua
-- [tasks.check]
-- depends = ["tset"]
-- [tasks.test]
-- luna = ["test"]
```

Use the task's name:

```lua
-- [tasks.check]
-- depends = ["test"]
-- [tasks.test]
-- luna = ["test"]
```

### E1004 task-script-missing

*the script of a task does not exist*

`script` names a Lua file of the project, relative to the root. It is
looked for when the task is about to run, so an earlier task may create
it; if it is not there then, the run stops.

```lua
-- [tasks.gen]
-- script = "scripts/gen.lua"      -- but there is no scripts/gen.lua
```

Create the file, or fix the path:

```lua
-- [tasks.gen]
-- script = "scripts/generate.lua"
```

### E1005 task-script-and-luna

*a task with both `script` and `luna`*

A task runs one thing: a Lua file (`script`) or luna itself (`luna`).
To do both, make two tasks and a third one that depends on them.

```lua
-- [tasks.release]
-- script = "scripts/notes.lua"
-- luna = ["build"]
```

```lua
-- [tasks.notes]
-- script = "scripts/notes.lua"
-- [tasks.build]
-- luna = ["build"]
-- [tasks.release]
-- depends = ["notes", "build"]
```

### E1006 task-empty

*a task with nothing to run and nothing to depend on*

A task has a `script`, a `luna` command, or `depends` (a group). With
none of them it does nothing.

```lua
-- [tasks.check]
-- desc = "Everything"
```

```lua
-- [tasks.check]
-- desc = "Everything"
-- depends = ["fmt", "lint", "test"]
```

### E1007 task-failed

*a task ended with a failure: the run stops there*

A task failed when its program exited with a code other than 0 or was
killed by a signal. The tasks after it do not run, and `luna task` exits
with the same code (128 + n for signal n). Read the task's own output
above this message.

```lua
-- [tasks.test]
-- luna = ["test"]
-- luna task test      -- a test fails: exit code 1
```

Fix what the task reports, and run it again.

```lua
-- luna task test
```

### E1008 task-name

*a task name luna does not accept*

A task name is lowercase letters and digits, with `_`, `:` and `-` after
the first character, and at most 64 characters (`db:seed`, `gen-docs`).

```lua
-- [tasks."Gen Docs"]
-- script = "scripts/docs.lua"
```

```lua
-- [tasks.gen-docs]
-- script = "scripts/docs.lua"
```

## E11 

### E1101 build-script-failed

*build.lua stopped with an error*

`luna build`, `luna run` and `luna test` run the project's `build.lua`
before they build. The script ran, and it stopped: it raised an error,
called `build.fail`, or its process ended before it finished (for
example, it was killed). The message names the script's file and line.

```lua
-- build.lua
local build = require("@std.build")
error("the data directory is missing")
```

Fix what the message says, then run the command again. A script that
needs a file checks for it, and says what to do:

```lua
-- build.lua
local build = require("@std.build")
local fs = require("@std.fs")
if not fs.is_dir("data") then
  error("create the data directory first: mkdir data")
end
```

### E1102 build-permission

*build.lua needs a permission it does not have*

`build.lua` runs in a sandbox: it reads the project's files and luna's,
writes only under `build.out`, and has no network, no programs and no
environment variables. Anything more is a permission, as in Deno. When the
script reaches for something it was not given, the operation fails with
this code, and the message says what to pass to grant it.

Running any program is the `run` permission: `run:luna` for luna itself,
`run:<name>` for a program the script built and for a host program. A
program runs with your rights, outside the sandbox. A header, an `#embed`
file or a source that the compiler reads outside the project needs
`read:<path>` too.

```lua
-- build.lua
local fs = require("@std.fs")
print(fs.read("/etc/hostname"))   -- nil, "reading /etc/hostname is not allowed…", "permission"
```

Give the permission for the command (`--allow-read=/etc`), or for the
project in `Luna.toml`:

```lua
-- Luna.toml
-- [build]
-- allow = ["read:/etc"]
```

### E1103 build-sandbox

*build.lua tried something its sandbox never allows*

`build.lua` runs in a sandbox. Some things are not a permission to give:
loading bytecode, `debug`, `package.loadlib`, `io.popen`, `os.execute`,
`getfenv`, `setfenv`, `dofile`, `loadfile`, the clock and randomness
(they are fixed, so the same inputs give the same outputs), the `@std`
modules that reach the system (`process`, `net`, `env`, `time`…), luna's
own modules, writing anywhere but `build.out`, and the compiler flags that
could read or write a file (`-o`, `-MF`, `-I`, `-include`, `@file`,
`-Xclang`, `-Wl,-Map=`…: use `includes`, `defines` and `std`). The sources
of `build.cc` are C and C++ (`.c`, `.cc`, `.cpp`, `.cxx`): assembly
(`.s`, `.S`) and headers are not, and neither is inline assembly that
reads a file (`.incbin`, `.include`) or builds other directives from
pieces (`.macro`, `.rept`, `.irp`): the assembler reads files that
the compiler's dependency list does not show. The script stops with this
code and the name of what it reached for.

```lua
-- build.lua
io.popen("date")
```

Use what the build offers instead: `build.env` for a variable,
`build.run` for a program it may run, `build.file` and `build.module` for
what the script generates.

```lua
-- build.lua
local build = require("@std.build")
build.file("stamp.txt", "built")
```

### E1104 build-module-clash

*build.lua generates a module that a source file has the name of*

`build.module(name, source)` adds a Lua module to the program. If the
project's sources already have a file for that name (next to the entry,
or in its `lib/`), `require` would find one of them first, and the
other would never be used. luna refuses the build instead of choosing.

```lua
-- build.lua generates "version", and src/version.lua exists
-- build.module("version", "return 1")
```

Rename the generated module, or remove the source file.

```lua
-- build.module("generated_version", "return 1")
```

### E1105 build-script-missing

*`[build] script` names a file that does not exist*

`[build] script` of `Luna.toml` gives the build script's path, relative
to the project's root. Without it, `build.lua` is used when it exists.
A script that is named and missing is an error, not a project without
a script.

```lua
-- Luna.toml
-- [build]
-- script = "tools/build.lua"   (there is no tools/build.lua)
```

Create the file, correct the path, or write `script = false` to run no
script.

```lua
-- Luna.toml
-- [build]
-- script = false
```

### E1106 build-c-failed

*a C or C++ step of build.lua failed*

`build.cc`, `build.archive` and `build.executable` run luna's own
compiler, archiver and linker. When one of them fails, the build stops;
the messages above are the compiler's own, and this error names the step.

```lua
-- build.lua
local build = require("@std.build")
build.cc({ sources = { "c/fast.c" } })   -- c/fast.c has a syntax error
```

Fix what the compiler says, then run the command again. A step that
fails only for one target can be told apart with `build.target`:

```lua
-- build.lua
local build = require("@std.build")
if build.target.arch == "x86_64" then
  build.cc({ sources = { "c/fast_x86.c" } })
end
```

### E1107 build-name-twice

*build.lua uses a module name twice*

A native module declared with `build.native` is required by its name, as
a Lua module is. Two native modules, or a native module and a generated
Lua module, cannot have the same name: `require` could return only one.
Names that make the same `luaopen_` symbol (`a.b` and `a_b`) and the names
of Lua's own libraries (`os`, `string`, `io`…) clash too.

```lua
-- build.lua
local build = require("@std.build")
build.native("fast", build.cc({ sources = { "c/a.c" } }))
build.native("fast", build.cc({ sources = { "c/b.c" } }))   -- E1107
```

Give each one its own name:

```lua
-- build.lua
local build = require("@std.build")
build.native("fast_a", build.cc({ sources = { "c/a.c" } }))
build.native("fast_b", build.cc({ sources = { "c/b.c" } }))
```

### E1108 build-native-not-loadable

*a native module of build.lua cannot be loaded in a benchmark or a doctest*

A native module made by `build.native` is linked into a program: luna is
a static binary and loads no shared objects. `luna build` links it into
the binary, `luna run` of a project builds that program (for the host,
in debug) and runs it, and `luna test` does the same for each test file
that requires one. Benchmarks (`luna test --bench`) and doctests run
inside luna itself, so one of them that requires a native module gets
this error.

```lua
-- bench/fast_bench.lua
local bench = require("@std.bench")
bench("fast", function()
  require("fast")   -- E1108 in luna test --bench
end)
```

Measure the native module through a program: `luna run` one, or build
it and run it. A test file may require it (`luna test`), and what a
benchmark or an example needs to load can be Lua:

```lua
-- bench/fast_bench.lua
local bench = require("@std.bench")
bench("the wrapper", function()
  local fast = require("fast_wrapper")   -- Lua, made by build.module
end)
```

### E1109 build-hash-mismatch

*a file that build.fetch downloaded has another hash*

`build.fetch` takes the SHA-256 of the file it downloads. The bytes it got
do not have that hash, so nothing was kept or used: the build stops. The
message has both hashes.

```lua
-- build.lua
local build = require("@std.build")
build.fetch({ url = "https://example.org/lib-1.2.tar.gz", sha256 = "0000000000000000000000000000000000000000000000000000000000000000" })
```

If you trust the new file, take the hash from the message (or from the
project that publishes it) and put it in `sha256`. If you did not expect
it, do not: the file changed behind the URL.

```lua
-- build.lua
local build = require("@std.build")
build.fetch({ url = "https://example.org/lib-1.2.tar.gz", sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08" })
```

### E1110 build-no-entry

*the project has no Lua entry*

`[build] entry = false` says the project has no Lua program: only its
build script runs, and it installs what it made. `luna run` needs a
program, so it stops. `luna build` with no entry also needs a build script.

```lua
-- Luna.toml
-- [build]
-- entry = false
```

Run the program it builds some other way, or give the project an entry:

```lua
-- Luna.toml
-- [build]
-- entry = "src/main.lua"
```

### E1111 build-module-outside

*@std.build is required outside build.lua*

`@std.build` is the build script's: it exists only in `build.lua` (and in
the modules that script requires, while the script runs). A program that
requires it would fail as it loads it, so `luna build` refuses it, and
`luna run` and `luna test` raise the same message.

```lua
-- src/main.lua
local build = require("@std.build")   -- E1111 in luna build
print(build.mode)
```

Do the work in `build.lua` and hand the result to the program as a
module (`build.module`), or a file (`build.file`):

```lua
-- build.lua
local build = require("@std.build")
build.module("mode", ("return %q"):format(build.mode))
```

### E1112 build-install-link

*luna build would write through a link*

`luna build` writes the binary, and `build.install(path, dest)` copies a
file the script made (under `dest`), into the project's output directory
(`[build] output`, `dist` by default). If the output directory, or a
directory of `dest` below it, is a link, the write would land wherever the
link leads, which may be outside the project: a repository can commit a
link named `dist` that points at `$HOME`. luna refuses, and writes nothing. (A directory given with `-o` is
the user's choice and may be a link; only what is under it is checked.)

```lua
-- dist is a link to ~/elsewhere (ln -s ~/elsewhere dist)
local build = require("@std.build")
build.install(build.out .. "/tool", "bin/tool")   -- E1112 in luna build
```

Remove the link and let luna make `dist` (`rm dist`), or choose a directory
of the project that is a real one in `[build] output`:

```lua
-- Luna.toml
-- [build]
-- output = "out"
```

### E1113 build-source-date-epoch

*SOURCE_DATE_EPOCH is not a whole number of seconds*

`SOURCE_DATE_EPOCH` fixes the date a build sees: `os.time()` in `build.lua`
and `__DATE__`, `__TIME__` and `__TIMESTAMP__` in the C it compiles. It
must be a whole number of seconds since 1970, in plain digits, between 0
and 253402300799 (the end of the year 9999): no sign, fraction, exponent,
hexadecimal or spaces (`nan`, `1e9`, `0x10`, `-1`). An empty one is the
same as none. A project with a build script fails with this code at the
start, before the script runs.

```lua
-- SOURCE_DATE_EPOCH=1e9 luna build
local build = require("@std.build")   -- E1113
```

Write the seconds in digits:

```lua
-- SOURCE_DATE_EPOCH=1000000000 luna build
local build = require("@std.build")
print(os.time())   -- 1000000000
```

## E12 

### E1201 bad-dependency-name

*a name that is not <host>/<path>, the path of a git repository*

A dependency is named by the path of its git repository, without a scheme
(`github.com/rxi/json.lua`). Anything else is refused: a bare name such as
`inspect` names no repository, and luna never guesses a source.

```lua
-- Luna.toml
-- [dependencies]
-- "inspect" = "~> 3.1"
```

Name the repository: `luna add github.com/kikito/inspect.lua`.

### E1202 missing-dependency

*a required module that no dependency gives*

The code requires a module that the project, `@std` and the locked
dependencies do not give. `luna tidy` never guesses where a module comes
from: name the source with `luna add`.

```lua
-- src/main.lua
local inspect = require("inspect")   -- no project file, no dependency
```

Add the dependency that gives it (`luna add github.com/kikito/inspect.lua`),
or write the module in the project.

### E1203 dependency-lock

*Luna.lock cannot be read, or a tree does not match its hash*

`Luna.lock` pins every dependency to the hash of its files (`tree = "h1:..."`).
This error says that the lock does not parse, has a version luna does
not know, or that the files of a package are not the ones pinned: the
host served other bytes for a tag or a commit, or a tree in luna's cache
was changed. luna never rewrites the lock to hide it.

```lua
-- Luna.lock
-- version = 7
```

If you trust the new content, delete the package's table from `Luna.lock`
and run `luna tidy`; otherwise keep the lock and find out who changed the
source.

### E1204 dependency-conflict

*no version satisfies every requirement*

A package appears once in a program, so one version must satisfy every
requirement on it: the project's and those of the other dependencies.
The message lists each requirement and who made it.

```lua
-- Luna.toml
-- [dependencies]
-- "github.com/kikito/inspect.lua" = "v3.1.0"   -- while another package wants v2.0.0
```

Relax a requirement in `Luna.toml`, or add the version the others accept
(`luna add github.com/kikito/inspect.lua@v2.0.0`).

### E1205 module-clash

*a module name given twice*

Two packages give the same module name, or a package gives a name that the
project or `@std` already has. Lua keeps one module per name, so luna
refuses to pick one silently. The message names both owners.

The same goes for what a dependency's `build.lua` generates: its modules must
be below a name the package owns (its own modules, or its short name:
`json.version` for a package that gives `json`), and may not be a name of
`@std`, `luna` or Lua, one the project has, or one another package or script
has. A script cannot take over a module of the project this way. The files
the scripts generate (`build.file`) share one directory, so a path that two
scripts make (two dependencies', or one and the project's own) is refused too.

```lua
-- two dependencies that both contain json.lua: require("json") is ambiguous
```

Remove one of the dependencies, or rename the module in the project.

### E1206 dependencies-not-editable

*[dependencies] in a form luna cannot edit*

luna rewrites only the text of the `[dependencies]` table. A table written
inline (`dependencies = { ... }`) or with dotted keys cannot be edited without
losing what you wrote, so luna stops.

```lua
-- Luna.toml
-- [package]
-- dependencies = { "github.com/rxi/json.lua" = "v0.1.2" }
```

Write the table as `[dependencies]`, with one `"name" = "requirement"` per line.

### E1207 dependency-offline

*a tree that must be fetched while offline*

`--offline` (or `LUNA_OFFLINE=1`) forbids the network, and a locked tree is not
in luna's cache.

```lua
-- LUNA_OFFLINE=1 luna run
```

Run the command once online, or without `--offline`, to fill the cache.

### E1208 git-host-unsupported

*a git host luna cannot fetch from*

luna fetches a repository's tree as the host's archive of a commit, and knows
that of GitHub, GitLab, Codeberg and other Forgejo or Gitea hosts and
sourcehut. A host with no such archive is not supported yet.

```lua
-- Luna.toml
-- [dependencies]
-- "git.example.org/me/lib" = "v1.0.0"
```

Use a mirror on a supported host.

### E1209 dependency-network

*a network or HTTP failure*

A download failed: the connection, a status that is not 200, a redirect to a
host that is not HTTPS, or an answer larger than the limit. The message has
the URL and what happened.

```lua
-- https://github.com/rxi/json.lua/info/refs: 502
```

Try again; behind a proxy, check `HTTPS_PROXY`.

### E1210 dependency-version-missing

*a version, tag or commit that does not exist*

The source has no such version of the package, or no tag that satisfies the
requirement.

```lua
-- luna add github.com/rxi/json.lua@v9.9.9
```

List what exists on the host (the tags of the repository) and name one of
them.

### E1211 dependencies-mirror-link

*the project's .luna/deps is, or is under, a link*

`luna add`, `luna tidy` and the commands that run a program make `.luna/deps/`
match `Luna.lock`: they write the modules of the dependencies there and remove
what the lock no longer has. They never do it through a link, because a link
could lead out of the project and luna would write, or empty, what is there.

```lua
-- shell: ln -s /somewhere/else .luna/deps
```

Remove the link (`rm .luna/deps`) and run the command again: it makes the
directory itself.

### E1212 dependencies-busy

*another luna is changing this project's dependencies*

`luna add`, `luna tidy` and the fetch that `luna run`, `test` and `build` do
read `Luna.toml`, `Luna.lock` and `.luna/deps/` and write them back, so only
one of them works on a project at a time (`.luna/lock` holds the process that
does). This one waited 30 seconds for it. A lock whose process is gone is
taken over by itself.

```lua
-- two shells: luna add github.com/a/b  and  luna add github.com/c/d
```

Wait for the other command, or end it, and run this one again.

### E1213 dependencies-too-many

*the dependencies need too many packages*

Resolving the requirements reached more than 1000 packages, which no real
project needs; luna stops instead of fetching on without end (a package may
name others that name others).

```lua
-- Luna.toml: a dependency whose own requirements fan out forever
```

Remove the dependency that brings them in, or ask its author to cut theirs.

### E1214 dependencies-test-hosts

*LUNA_DEPS_TEST_HOSTS has an entry that is not a loopback http base*

`LUNA_DEPS_TEST_HOSTS` points luna's downloads at test servers:
`host=base,host=base`, where each base is an `http://` address of this machine
(`127.0.0.1`, `localhost` or `[::1]`, with no user name or password). An entry
that is anything else is refused before a request is made: ignoring it would
send luna to the real host.

```lua
-- shell: LUNA_DEPS_TEST_HOSTS=github.com=https://example.org luna add github.com/a/b
```

Write the entry as `github.com=http://127.0.0.1:4000`, or unset the variable.

### E1215 dependencies-cache-untrusted

*the cache is not private to its user*

The cache is what luna trusts to tell a mirror it wrote (`.luna/deps/`) from one that came with a
repository: its key `deps.key` seals every mirror, and its trees are what the mirrors are made from. Luna
uses them only when they are this user's own: the key must be a regular file (never a link) owned by you with
no group or other permissions, and the cache directories must be yours and not writable by everybody.
Anything else, such as a shared CI cache restored from a job you do not trust, is refused.

```lua
-- shell: chmod 644 ~/.cache/luna/deps.key
```

Fix the owner and mode (`chmod 600` for the key, `chmod 755` for the directories), remove the cache
so luna makes it again, or set `LUNA_CACHE_DIR` to a directory of your own.

## E13 

### E1301 inline-code-missing

*luna -e needs the code to run*

`luna -e` runs the code that follows it, like Python's `-c`: nothing came after the flag, so there is
nothing to run. The code is one argument (quote it, so that the shell keeps it whole); the arguments after
it are the program's, in `arg` and `...`, and `arg[0]` is `-e`.

```lua
-- shell: luna -e
```

Give the code: `luna -e 'print(1 + 1)'`. To run a file, use `luna run file.lua`.

### E1302 stdin-is-terminal

*luna - reads a program from standard input, and it is a terminal*

`luna -` runs the program it reads from standard input, until the end of the input. When standard input is
a terminal there is no program to read, only a person who would have to end the input by hand.

```lua
-- shell: luna -
```

Pipe the program in (`echo 'print(1 + 1)' | luna -`, or `luna - < file.lua`), or give the code on the
command line with `luna -e 'print(1 + 1)'`. To type Lua and see the results as you go, start the REPL with
`luna repl` (or just `luna`, in a terminal).

### E1303 repl-argument-missing

*a REPL command needs an argument*

`:doc` shows the documentation of a name and `:load` runs a file, so each needs what to work on. Nothing
followed the command.

```lua
-- in the REPL: :load
```

Give it: `:doc @std.fs.read`, `:load setup.lua`. `:help` lists the commands.

### E1304 repl-file-unreadable

*the file of :load cannot be read*

`:load <file>` reads the file from the directory the REPL was started in. It does not exist or cannot be
read, so nothing ran.

```lua
-- in the REPL: :load missing.lua
```

Check the path (it is relative to where you started `luna repl`) and the file's permissions.

## E14 

### E1401 bridge-no-project

*luna bridge needs a project: there is no Luna.toml here or above*

The bridge's host serves one project: the directory with the `Luna.toml` that `luna bridge init` writes (a
`[bridge]` table holds its luna-side modules). The command found no `Luna.toml` in the current directory or
above it.

```lua
-- shell: cd /tmp && luna bridge serve
```

Run `luna bridge init` in the engine's project first, or `cd` into it.

### E1402 bridge-host-failed

*the bridge's host did not start*

`luna bridge serve --detach` starts the host in the background and waits for it to serve the project. It did
not: the host's log, in its directory under `$XDG_RUNTIME_DIR` (or luna's cache, `run/`), says why.

```lua
-- shell: luna bridge serve --detach   (in a directory that cannot be written)
```

Run `luna bridge serve` in the foreground to see the problem.

### E1403 bridge-write-failed

*a file of the bridge could not be written*

`luna bridge init` and `luna bridge bundle` write files (the SDK, `Luna.toml`, the binary). The
system refused one of them.

```lua
-- shell: luna bridge init /proc/nothing
```

Check that the directory exists and can be written.

### E1404 bridge-bundle-failed

*luna bridge bundle could not build the host's binary*

`luna bridge bundle` builds the host with `luna build`, holding the @std modules the engine's scripts use and
the luna-side modules. The build failed; its message comes before this one.

```lua
-- shell: luna bridge bundle -t windows/amd64
```

Fix the problem the build names (a luna-side module that does not compile, an unsupported target).

## E15 

### E1501 graph-no-entry

*this project has no Lua entry: pass a file to luna graph*

`luna graph` without a file draws the project's entry and what it requires. A project with
`[build] entry = false` has no Lua program (only a build script), so there is nothing to start from.

```lua
-- shell: luna graph        (in a project whose Luna.toml has `entry = false`)
```

Pass the file to start from: `luna graph src/app.lua`.

### E1502 graph-image-to-terminal

*an image cannot be written to a terminal: use -o or redirect the output*

`--format svg` and `--format treemap` make images, which a terminal cannot show. luna refuses to fill
the screen with markup.

```lua
-- shell: luna graph --format svg
```

Write it to a file, `luna graph --format svg -o modules.svg`, or pipe it: `luna graph --format svg > modules.svg`.

### E1503 graph-unknown-module

*--focus names a module that is not in the program's graph*

`--focus <module>` keeps what a module depends on and what uses it. The name must be one of the graph's
nodes: a module as it is required (`greet`), the entry's file, or an @std module (`@std.json`). Without
`--std`, an @std module's internal parts and native cores are not nodes.

```lua
-- shell: luna graph --focus nothing
```

List the names with `luna graph`; add `--std` to see @std's parts.

### E1504 graph-no-project

*--deps needs a project: there is no Luna.toml here or above*

`luna graph --deps` shows the packages of the project's `Luna.lock`. Outside a project there is no lock.

```lua
-- shell: cd /tmp && luna graph --deps
```

Run it inside a project (`luna init` makes one), or draw the modules of a file without `--deps`.

### E1505 graph-write-failed

*the output file of luna graph could not be written, or is a module of the program*

`-o <file>` writes the graph to a file. The system refused: the directory does not exist or cannot be
written. luna also refuses a file that is the entry or any module of the program (found through
links too), which the graph would overwrite.

```lua
-- shell: luna graph -o /proc/nothing/graph.txt
-- shell: luna graph -o src/main.lua
```

Check the path and its permissions, and write the graph somewhere that is not your source.

### E1506 graph-no-lock

*--deps: Luna.toml has dependencies but there is no Luna.lock*

`luna graph --deps` draws the packages pinned in `Luna.lock`. The project declares `[dependencies]` but has
no lock yet, so there is nothing to show, and luna graph never fetches or resolves anything itself.

```lua
-- shell: luna graph --deps     (a project with [dependencies] and no Luna.lock)
```

Run `luna tidy` to resolve and pin the dependencies, then draw them again.

## L1 Lints: correctness (deny)

### L1000 parse-error

*LuaLS's parser cannot read the code* · group `correctness`, `deny` by default

The file does not parse (a missing `end`, a stray symbol, `=` where `==`
was meant): Lua refuses to load it (E01xx), and LuaLS checks nothing
after the error. The message names what it expected.

```lua
if ready then
    start()
```

```lua
if ready then
    start()
end
```

### L1001 undefined-global

*a global nobody defines* · group `correctness`, `deny` by default

The name is read (or changed) as a global, but no file defines it and it
is none of Lua's: almost always a misspelling or a missing `local`.
Globals a host defines (`love`) go in `[lint] globals`.

```lua
pirnt("hello")
```

```lua
print("hello")
```

### L1002 undefined-field

*a field a value of a known type does not have* · group `correctness`, `deny` by default

The value's type is known (a module of `@std`, an annotated class) and it
has no such field: a misspelled function, a method of another type. It
fails at run time as E0204 or E0203.

```lua
local fs = require("@std.fs")
local text = fs.raed("notes.txt")
```

```lua
local text = fs.read("notes.txt")
```

### L1003 param-type-mismatch

*an argument of a type the parameter does not take* · group `correctness`, `deny` by default

The function's annotation (`---@param name type`) says what each
parameter takes; this argument cannot be that type.

```lua
local fs = require("@std.fs")
fs.read(42)
```

```lua
fs.read("notes.txt")
```

### L1004 assign-type-mismatch

*a value of the wrong type assigned to an annotated variable or field* · group `correctness`, `deny` by default

The variable or field is annotated (`---@type`, `---@field`) and gets a
value of another type.

```lua
---@type integer
local count = "three"
```

```lua
---@type integer
local count = 3
```

### L1005 return-type-mismatch

*a function returns a type its annotation does not allow* · group `correctness`, `deny` by default

`---@return type` promises what the function gives back; this `return`
breaks the promise, and every caller trusts it.

```lua
---@return integer
local function size() return "big" end
```

```lua
---@return integer
local function size() return 10 end
```

### L1006 missing-parameter

*a call with fewer arguments than the function needs* · group `correctness`, `deny` by default

The function's required parameters (not marked optional with `?`) are
not all given; the missing ones arrive as nil.

```lua
---@param a number
---@param b number
local function add(a, b) return a + b end
add(1)
```

```lua
add(1, 2)
```

### L1007 redundant-parameter

*a call with more arguments than the function takes* · group `correctness`, `deny` by default

The extra arguments are dropped: often a misplaced parenthesis or a
function that changed its parameters.

```lua
local function greet(name) print("hi " .. name) end
greet("ana", "!")
```

```lua
greet("ana")
```

### L1008 duplicate-index

*the same key twice in one table constructor* · group `correctness`, `deny` by default

The second value replaces the first: a copy-and-paste left behind, or a
key that should have been another.

```lua
local config = {port = 80, host = "a", port = 8080}
```

```lua
local config = {port = 8080, host = "a"}
```

### L1009 count-down-loop

*a numeric `for` from a high value to a low one without a negative step* · group `correctness`, `deny` by default

`for i = #t, 1 do` never runs: the default step is +1.

```lua
for i = #list, 1 do print(list[i]) end
```

```lua
for i = #list, 1, -1 do print(list[i]) end
```

### L1010 cast-type-mismatch

*a `---@cast` to a type the value cannot have* · group `correctness`, `deny` by default

`---@cast x T` tells the checker to treat `x` as `T`; `T` is not one of
the types `x` can hold.

```lua
---@type string
local s = "a"
---@cast s integer
```

```lua
---@type string|integer
local v = read()
---@cast v integer
```

### L1011 close-non-object

*a to-be-closed variable that is not an object* · group `correctness`, `deny` by default

A `<close>` variable needs a value with `__close`; this one has none
(Lua 5.4 syntax, which luna's 5.1 also refuses as E0113).

```lua
local x <close> = 1
```

```lua
local file = assert(io.open("a.txt"))
-- close it by hand in Lua 5.1
file:close()
```

### L1012 not-yieldable

*a call that waits, in a function that cannot wait* · group `correctness`, `deny` by default

A function annotated `---@async` (it waits) is called from one that is
not a coroutine context.

```lua
---@async
local function fetch() end
local function sync() fetch() end
```

```lua
---@async
local function caller() fetch() end
```

### L1013 global-in-nil-env

*a global used where `_ENV` is nil* · group `correctness`, `deny` by default

The code sets `_ENV` (or a `setfenv` environment) to nil, so no global
can be read or written there.

```lua
local _ENV = nil
print("x")
```

```lua
local print = print
local _ENV = nil
print("x")
```

### L1050 missing-std-module

*a require of a module @std does not have* · group `correctness`, `deny` by default

`require("@std.x")` (or `std.x`) names no module of @std: the program
fails as it loads it (E0302). Usually a misspelling.

```lua
local json = require("@std.jsno")
```

```lua
local json = require("@std.json")
```

### L1051 thread-upvalue

*a thread's function uses a local of the code around it* · group `correctness`, `deny` by default

`async.thread(fn)` and `pool:run(fn)` send `fn` as bytecode to a Lua
state of its own: the locals it captures (its upvalues) do not exist
there, and the call raises. Require modules inside the function and pass
values as arguments.

```lua
local json = require("@std.json")
async.thread(function(text) return json.decode(text) end, text)
```

```lua
async.thread(function(text)
    return require("@std.json").decode(text)
end, text)
```

### L1052 embed-unresolved

*an `embed.files`/`embed.file` call `luna build` cannot resolve* · group `correctness`, `deny` by default

`luna build` finds what to embed on the bytecode: literal strings, on a
local (or upvalue) holding a literal `require("@std.embed")`, or a call
chained on it. Anything else (a variable pattern, `embed` from a global
or another module) is not followed, and the binary fails at that call.

```lua
local embed = require("@std.embed")
local dir = "assets/*"
local assets = embed.files(dir)
```

```lua
local assets = embed.files("assets/*")
```

### L1053 format-arguments

*a literal format that gets fewer values than it takes, or a conversion Lua has not* · group `correctness`, `deny` by default

`string.format` takes one value per conversion (`%%` takes none). Too
few raise "bad argument"; a conversion Lua 5.1 has not (`%y`, `%b`)
raises "invalid option" (E0215). Too many values are dropped without an
error: that is L2054 (format-extra-arguments), a warning.

```lua
print(("%s has %d items"):format(name))
```

```lua
print(("%s has %d items"):format(name, #items))
```

### L1054 int64-number-compare

*an int64 compared with a plain number* · group `correctness`, `deny` by default

Lua 5.1 never compares a userdata with a number: `x < 10` raises for an
int64 (E0221), and `x == 10` is always false. Compare with a method, or
make the number an int64.

```lua
local int64 = require("@std.int64")
local size = int64("5000000000")
if size > 0 then end
```

```lua
if not size:le(0) then end
if size > int64(0) then end
if size:cmp(5) == 0 then end
```

## L2 Lints: suspicious (warn)

### L2001 need-check-nil

*a value that may be nil used without a check* · group `suspicious`, `warn` by default

The value's type includes nil (a function that returns `nil, message` on
failure, an optional field) and it is indexed or called as if it could
not be.

```lua
local fs = require("@std.fs")
local text = fs.read("a.txt")
print(text:upper())
```

```lua
local text = assert(fs.read("a.txt"))
print(text:upper())
```

### L2002 unbalanced-assignments

*fewer values than variables in an assignment* · group `suspicious`, `warn` by default

The variables without a value get nil: often a value forgotten.

```lua
local a, b = 1
```

```lua
local a, b = 1, 2
```

### L2003 redundant-value

*more values than variables in an assignment* · group `suspicious`, `warn` by default

The extra values are dropped.

```lua
local a = 1, 2
```

```lua
local a, b = 1, 2
```

### L2004 missing-return

*a function annotated to return that can end without `return`* · group `suspicious`, `warn` by default

`---@return` promises a value, and a path through the function reaches
its end without one.

```lua
---@return integer
local function sign(n) if n > 0 then return 1 end end
```

```lua
---@return integer
local function sign(n) if n > 0 then return 1 end return 0 end
```

### L2005 missing-return-value

*a `return` with fewer values than annotated* · group `suspicious`, `warn` by default

The annotation lists more return values than this `return` gives.

```lua
---@return integer, string
local function f() return 1 end
```

```lua
---@return integer, string
local function f() return 1, "one" end
```

### L2006 redundant-return-value

*a `return` with more values than annotated* · group `suspicious`, `warn` by default

The extra values are not part of the function's contract.

```lua
---@return integer
local function f() return 1, "one" end
```

```lua
---@return integer, string
local function f() return 1, "one" end
```

### L2007 newline-call

*a line starting with `(` that continues the previous one* · group `suspicious`, `warn` by default

Lua reads `f` and `(x)` on the next line as one call (5.1 refuses it,
E0107).

```lua
local f = g
(h or print)("hi")
```

```lua
local f = g;
(h or print)("hi")
```

### L2008 newfield-call

*a table constructor read as a call of the previous line* · group `suspicious`, `warn` by default

A `{` at the start of a line after an expression is a call with a table:
`f {x}`.

```lua
local t = f
{1, 2}
```

```lua
local t = f;
local list = {1, 2}
```

### L2009 ambiguity-1

*`a or b == c` or `not a == b`: precedence that misleads* · group `suspicious`, `warn` by default

`not` binds tighter than `==`, and `==` tighter than `or`: the code does
not group the way it reads.

```lua
if not count == 0 then end
```

```lua
if count ~= 0 then end
```

### L2010 different-requires

*one file required under two names* · group `suspicious`, `warn` by default

The same module is loaded twice (once per name), so it runs twice and
its state is split.

```lua
local a = require("lib.util")
local b = require("util")
```

```lua
local util = require("util")
```

### L2011 inject-field

*a new field set on a value of a class that does not declare it* · group `suspicious`, `warn` by default

The class (`---@class`) lists its fields; setting another one is usually
a misspelling of a declared one.

```lua
---@class Point
---@field x number
local p = {x = 1}
p.xx = 2
```

```lua
p.x = 2
```

### L2012 duplicate-set-field

*a field (often a method) defined twice* · group `suspicious`, `warn` by default

The second definition replaces the first.

```lua
function M.load() end
function M.load() end
```

```lua
function M.load() end
function M.reload() end
```

### L2013 discard-returns

*the result of a `---@nodiscard` function is dropped* · group `suspicious`, `warn` by default

The function says its result matters (`---@nodiscard`): dropping it
loses an error or a value.

```lua
---@nodiscard
local function open(p) return io.open(p) end
open("a.txt")
```

```lua
local file = assert(open("a.txt"))
```

### L2014 deprecated

*a use of something marked `---@deprecated`* · group `suspicious`, `warn` by default

The function or field is deprecated: it may go away; its annotation
names what replaces it.

```lua
local n = table.getn(list)
```

```lua
local n = #list
```

### L2015 invisible

*a private or protected member used from outside* · group `suspicious`, `warn` by default

The field is `---@private` or `---@protected` (or `---@package`): not
part of what others may use.

```lua
local conn = db:connect()
conn.socket:close()
```

```lua
conn:close()
```

### L2016 unreachable-code

*code after a `return`, an `error` or an endless loop* · group `suspicious`, `warn` by default

It can never run: a statement left after `return`, or code after
`error(...)`.

```lua
local function f()
    return 1
    print("never")
end
```

```lua
local function f()
    print("now")
    return 1
end
```

### L2017 code-after-break

*code after `break` in the same block* · group `suspicious`, `warn` by default

`break` leaves the loop; what follows it in the block never runs.

```lua
for _, x in ipairs(list) do
    break
    print(x)
end
```

```lua
for _, x in ipairs(list) do
    print(x)
    break
end
```

### L2018 missing-fields

*a table of a class without its required fields* · group `suspicious`, `warn` by default

The table is typed as a class (`---@type Point`) whose fields are not
optional, and some are missing.

```lua
---@class Point
---@field x number
---@field y number
---@type Point
local p = {x = 1}
```

```lua
---@type Point
local p = {x = 1, y = 2}
```

### L2050 unchecked-result

*the `nil, message, code` of an @std function is dropped* · group `suspicious`, `warn` by default

@std functions that can fail return `nil, message, code`
(internals/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.

```lua
local fs = require("@std.fs")
fs.write("out.txt", data)
```

```lua
assert(fs.write("out.txt", data))
local ok, err = fs.write("out.txt", data)
if not ok then print(err) end
```

### L2051 non-literal-require

*a require of a value instead of a literal name* · group `suspicious`, `warn` by default

`luna build` puts in a binary the modules required by literal names: one
required by a value is missing there and fails at run time (`luna build`
warns W0301). `luna run` finds it either way.

```lua
local name = "handlers." .. kind
local handler = require(name)
```

```lua
local handlers = {
    json = require("handlers.json"),
    text = require("handlers.text"),
}
local handler = handlers[kind]
```

### L2052 pcall-of-call

*`pcall(f(x))`: the call runs before pcall* · group `suspicious`, `warn` by default

`pcall(f(x))` calls `f` first and gives pcall its result: an error of
`f` is not caught. `pcall(f, x)` calls `f` inside pcall. Not reported
when the call returns a function.

```lua
local ok, value = pcall(json.decode(text))
```

```lua
local ok, value = pcall(json.decode, text)
```

### L2053 self-assignment

*a variable or field assigned to itself* · group `suspicious`, `warn` by default

`x = x` does nothing: another name was meant, or it is left over.

```lua
config.port = config.port
```

```lua
config.port = options.port
```

### L2054 format-extra-arguments

*a literal format that gets more values than it takes* · group `suspicious`, `warn` by default

`string.format` drops the values its format has no conversion for,
without an error: usually a conversion left out, or a value that went
to the wrong call. (Fewer values than conversions is L1053, an error.)

```lua
print(("%s has items"):format(name, #items))
```

```lua
print(("%s has %d items"):format(name, #items))
```

## L3 Lints: style (warn)

### L3001 unused-local

*a local that is never read* · group `style`, `warn` by default

The variable is set and never used: dead code, or a name used where
another was meant. Name it `_` or `_name` when it must stay (a value in
a multiple assignment).

```lua
local count = 0
local name, rest = parse(line)
print(name)
```

```lua
local name, _rest = parse(line)
print(name)
```

### L3002 unused-function

*a local function that is never called* · group `style`, `warn` by default

Nothing calls it: dead code, or the call uses another name.

```lua
local function helper() end
```

```lua
-- remove it, or call it
```

### L3003 unused-label

*a label no `goto` jumps to* · group `style`, `warn` by default

A `::label::` without its `goto` (Lua 5.2+ syntax).

```lua
::continue::
```

```lua
-- remove the label
```

### L3004 unused-vararg

*a function takes `...` and never uses them* · group `style`, `warn` by default

The function declares variable arguments it never reads.

```lua
local function log(msg, ...) print(msg) end
```

```lua
local function log(msg) print(msg) end
```

### L3005 redefined-local

*a local declared again in the same scope* · group `style`, `warn` by default

`local x` twice in one block hides the first: often meant as an
assignment.

```lua
local total = 0
local total = total + 1
```

```lua
local total = 0
total = total + 1
```

### L3006 empty-block

*an empty `if`, loop or `do` block* · group `style`, `warn` by default

An empty block does nothing: unfinished code, or a condition left
behind.

```lua
if ready then end
```

```lua
if ready then start() end
```

### L3007 redundant-return

*a `return` with nothing at the end of a function* · group `style`, `warn` by default

A function returns by itself at its end.

```lua
local function f() print(1) return end
```

```lua
local function f() print(1) end
```

### L3008 lowercase-global

*a global with a lowercase name: usually a missing `local`* · group `style`, `warn` by default

Setting `count = 0` without `local` makes a global every file shares.
luna's modules return a table; they need no globals.

```lua
count = 0
```

```lua
local count = 0
```

### L3009 trailing-space

*spaces at the end of a line (luna fmt removes them)* · group `style`, `allow` by default

Layout is `luna fmt`'s: this lint is off by default.

```lua
local x = 1
```

```lua
local x = 1
```

### L3050 std-alias

*`require("std.x")` instead of `require("@std.x")`* · group `style`, `warn` by default

`std.x` is an alias the runtime accepts; `@std.x` is the module's name.
One spelling makes modules easy to find (`luna lint --fix` rewrites it).

```lua
local fs = require("std.fs")
```

```lua
local fs = require("@std.fs")
```

### L3051 redundant-nil

*`local x = nil`* · group `style`, `warn` by default

A local without a value starts as nil.

```lua
local result = nil
```

```lua
local result
```

## L4 Lints: complexity (warn)

### L4001 unnecessary-assert

*an `assert` of a value that cannot be false or nil* · group `complexity`, `warn` by default

**Retired:** LuaLS 3.19 does not have this diagnostic (it is commented out of its list).

The checker knows the value is always truthy: the `assert` checks
nothing.

```lua
local t = assert({})
```

```lua
local t = {}
```

### L4002 cast-local-type

*a local gets a value of another type than it started with* · group `complexity`, `warn` by default

A variable that changes type midway is hard to follow (and to check);
use a second variable.

```lua
local id = "42"
id = tonumber(id)
```

```lua
local text = "42"
local id = tonumber(text)
```

### L4050 flippable-negation

*`not (a == b)` instead of `a ~= b`* · group `complexity`, `warn` by default

The negation of a comparison reads better as the opposite comparison.

```lua
if not (kind == "file") then end
```

```lua
if kind ~= "file" then end
```

### L4051 bool-comparison

*a boolean compared with `true` or `false`* · group `complexity`, `warn` by default

`ok == true` is `ok`, and `ok == false` is `not ok`, when `ok` is a
boolean (only then: for a value that may be nil, `== false` and `not`
differ, and it is not reported).

```lua
local ok = fs.exists(path)
if ok == false then end
```

```lua
if not ok then end
```

## L5 Lints: perf (warn)

### L5050 concat-in-loop

*a string grown with `..` in a loop* · group `perf`, `warn` by default

Lua strings are immutable: `s = s .. x` copies all of `s` at each step,
which is quadratic in the length. Collect the parts in a table and join
them once.

```lua
local out = ""
for _, line in ipairs(lines) do out = out .. line .. "\n" end
```

```lua
local parts = {}
for _, line in ipairs(lines) do parts[#parts + 1] = line end
local out = table.concat(parts, "\n") .. "\n"
```

### L5051 table-insert-append

*`table.insert(t, v)` to append* · group `perf`, `warn` by default

`t[#t + 1] = v` appends without a function call. `luna lint --fix`
leaves it to you: `table.insert` sets without `__newindex` and reads the
length after the value is computed, so the two differ for a table with a
metatable or a value whose call appends too.

```lua
table.insert(items, item)
```

```lua
items[#items + 1] = item
```

## L6 Lints: pedantic (allow)

### L6001 no-unknown

*a variable whose type the checker cannot infer* · group `pedantic`, `allow` by default

Strict typing: every value should have a known type (annotate it).

```lua
local value = read()
```

```lua
---@type string
local value = read()
```

### L6002 global-element

*any global set in a file* · group `pedantic`, `allow` by default

A stricter `lowercase-global`: no globals at all.

```lua
VERSION = "1.0"
```

```lua
local VERSION = "1.0"
```

### L6003 undefined-env-child

*a global read in an environment that does not define it* · group `pedantic`, `allow` by default

A function with a custom environment (`setfenv`) reads a name that
environment does not have.

```lua
local env = {}
setfenv(f, env) -- f reads print
```

```lua
local env = {print = print}
setfenv(f, env)
```

### L6004 await-in-sync

*a waiting call in a function not marked `---@async`* · group `pedantic`, `allow` by default

Strict async annotations: a function that calls an `---@async` one is
itself async.

```lua
local function load() fetch() end -- fetch is ---@async
```

```lua
---@async
local function load() fetch() end
```

### L6005 spell-check

*a misspelled word in a name or a string* · group `pedantic`, `allow` by default

A dictionary check of identifiers and strings.

```lua
local recieve = 1
```

```lua
local receive = 1
```

### L6006 name-style-check

*a name that does not follow the naming style* · group `pedantic`, `allow` by default

Names in snake_case (luna's style for locals and functions).

```lua
local myValue = 1
```

```lua
local my_value = 1
```

### L6007 codestyle-check

*code not in the formatter's style* · group `pedantic`, `allow` by default

What `luna fmt` would change, reported instead of fixed.

```lua
local x=1
```

```lua
local x = 1
```

### L6008 missing-global-doc

*a global function without annotations* · group `pedantic`, `allow` by default

Every global function documents its parameters and returns.

```lua
function greet(name) end
```

```lua
---@param name string
function greet(name) end
```

### L6009 missing-local-export-doc

*an exported function of a module without annotations* · group `pedantic`, `allow` by default

Functions a module returns document their parameters and returns
(luna's convention for @std).

```lua
local M = {}
function M.add(a, b) return a + b end
return M
```

```lua
---@param a number
---@param b number
---@return number
function M.add(a, b) return a + b end
```

### L6010 incomplete-signature-doc

*an annotated function with some parameters or returns undocumented* · group `pedantic`, `allow` by default

Once a function has annotations, they cover every parameter and return.

```lua
---@param a number
local function add(a, b) return a + b end
```

```lua
---@param a number
---@param b number
---@return number
local function add(a, b) return a + b end
```

## L7 Lints: annotations (warn)

### L7001 undefined-doc-name

*an annotation names a type nobody defines* · group `annotations`, `warn` by default

`---@param x Foo` with no `---@class Foo` or `---@alias Foo` anywhere.

```lua
---@param p Pointt
local function draw(p) end
```

```lua
---@param p Point
local function draw(p) end
```

### L7002 undefined-doc-class

*a class inherits from a class nobody defines* · group `annotations`, `warn` by default

`---@class B: A` where `A` does not exist.

```lua
---@class Dog: Animall
```

```lua
---@class Dog: Animal
```

### L7003 undefined-doc-param

*a `---@param` for a parameter the function does not have* · group `annotations`, `warn` by default

The annotation names a parameter that is not in the function's list.

```lua
---@param nme string
local function greet(name) end
```

```lua
---@param name string
local function greet(name) end
```

### L7004 duplicate-doc-param

*a parameter annotated twice* · group `annotations`, `warn` by default

Two `---@param` for one parameter: one is stale.

```lua
---@param a number
---@param a string
local function f(a) end
```

```lua
---@param a number
local function f(a) end
```

### L7005 duplicate-doc-field

*a class field annotated twice* · group `annotations`, `warn` by default

Two `---@field` with one name in a class.

```lua
---@class P
---@field x number
---@field x string
```

```lua
---@class P
---@field x number
```

### L7006 duplicate-doc-alias

*an alias or class defined twice* · group `annotations`, `warn` by default

Two definitions of one type name; one shadows the other.

```lua
---@alias Id string
---@alias Id integer
```

```lua
---@alias Id integer
```

### L7007 doc-field-no-class

*a `---@field` outside a class* · group `annotations`, `warn` by default

`---@field` belongs right after a `---@class`.

```lua
---@field x number
local p = {}
```

```lua
---@class Point
---@field x number
local p = {}
```

### L7008 circle-doc-class

*classes that inherit from each other* · group `annotations`, `warn` by default

`A: B` and `B: A`: inheritance in a circle.

```lua
---@class A: B
---@class B: A
```

```lua
---@class A
---@class B: A
```

### L7009 unknown-diag-code

*a `---@diagnostic` comment names no lint* · group `annotations`, `warn` by default

`---@diagnostic disable: <name>` takes lint names (`luna lint --list`).

```lua
---@diagnostic disable-next-line: unused-locals
```

```lua
---@diagnostic disable-next-line: unused-local
```

### L7010 unknown-cast-variable

*a `---@cast` of a variable that does not exist* · group `annotations`, `warn` by default

The cast names a variable not in scope.

```lua
---@cast vlaue string
```

```lua
---@cast value string
```

### L7011 unknown-operator

*an `---@operator` annotation for an operator Lua has not* · group `annotations`, `warn` by default

`---@operator` takes Lua's metamethod names (`add`, `sub`, `concat`…).

```lua
---@operator plus(Vec): Vec
```

```lua
---@operator add(Vec): Vec
```

## L8 Lints: doc (`luna doc`; per lint)

### L8001 broken-doc-link

*an intra-doc link names nothing the docs know* · group `doc`, `warn` by default

`` [`name`] `` in a doc comment links to that item. It is looked up from
the item's module, then in the project, then in @std; this one names
nothing there, so the page shows it as code without a link.

```lua
--- Greets in [`greet.helo`]'s language.
function greet.hi(name) end
```

Name the item as `require` and the code name it:

```lua
--- Greets in [`greet.hello`]'s language.
function greet.hi(name) end
```

### L8002 doctest-failed

*an example of the docs raises or its --> does not hold* · group `doc`, `deny` by default

Every ```` ```lua ```` block of the docs runs as a test (`luna test`,
`luna doc --check`). This one raised, or a value after `-->` is not what
the code gives.

```lua
--- ```lua
--- greet.hello("Ada") --> "Hi, Ada!"
--- ```
function greet.hello(name) return "Hello, " .. name .. "!" end
```

Correct the example (`luna doc --fix` writes the values the code gives),
or the code:

```lua
--- ```lua
--- greet.hello("Ada") --> "Hello, Ada!"
--- ```
function greet.hello(name) return "Hello, " .. name .. "!" end
```

At `allow`, the doctests do not run.

### L8003 private-doc-link

*the docs of a public item link to a private one* · group `doc`, `warn` by default

A private item has no page on the site (unless `--private`), so a public
item's link to it leads nowhere a reader can follow.

```lua
--- Parses with [`parser._scan`].
function parser.parse(text) end
```

Link to something public, or say it in words:

```lua
--- Parses the text, token by token.
function parser.parse(text) end
```

### L8004 topics-unknown-item

*a module's Topics list an item it does not have* · group `doc`, `warn` by default

Under `# Topics`, each `##` group lists items of the module with
`` [`name`] ``; this name is not one of the module's items.

```lua
-- # Topics
-- ## Reading
-- - [`reed`]
```

List the item by its name:

```lua
-- # Topics
-- ## Reading
-- - [`read`]
```

### L8050 missing-doc

*a public item of a module without docs* · group `doc`, `allow` by default

A function or value that a module returns, with no comment: its page
has a name and nothing else.

```lua
local greet = {}
function greet.hello(name) return "Hello, " .. name end
return greet
```

Say what it does, in a `---` comment above it:

```lua
local greet = {}
--- Greets someone by name.
function greet.hello(name) return "Hello, " .. name end
return greet
```

### L8051 missing-param-type

*a public function's parameter without a ---@param type* · group `doc`, `allow` by default

The docs, the editor and the type checks know a parameter's type from
its `---@param`. `luna doc --annotate` (and `luna lint --fix`) writes the
type LuaLS infers, when it infers one.

```lua
function greet.hello(name, times) end
```

```lua
---@param name string
---@param times integer
function greet.hello(name, times) end
```

### L8052 missing-return-doc

*a public function that returns values without ---@return* · group `doc`, `allow` by default

A function that returns something says what, with `---@return`.
`luna doc --annotate` (and `luna lint --fix`) writes the type LuaLS
infers, when it infers one.

```lua
function greet.hello(name) return "Hello, " .. name end
```

```lua
---@return string
function greet.hello(name) return "Hello, " .. name end
```

### L8053 bare-url

*a URL in the docs that is not a link* · group `doc`, `allow` by default

CommonMark makes a link of `<https://…>` or `[text](https://…)`; a bare
URL stays text on the site.

```lua
--- See https://www.lua.org/manual/5.1/ for the details.
function m.f() end
```

```lua
--- See <https://www.lua.org/manual/5.1/> for the details.
function m.f() end
```

### L8054 unknown-doc-section

*a heading in an item's docs that is not one of the sections* · group `doc`, `allow` by default

An item's docs have the sections `# Examples`, `# Errors`, `# Raises`
and `# Notes`; another heading is probably one of them misspelt.

```lua
--- Reads a file.
---
--- # Example
function m.read(path) end
```

```lua
--- Reads a file.
---
--- # Examples
function m.read(path) end
```

### L8055 missing-example

*a public function whose docs have no example* · group `doc`, `allow` by default

An example shows how a function is called, and it is checked: every
```` ```lua ```` block runs as a doctest.

```lua
--- Greets someone by name.
function greet.hello(name) end
```

```lua
--- Greets someone by name.
---
--- ```lua
--- greet.hello("Ada") --> "Hello, Ada!"
--- ```
function greet.hello(name) end
```

## W03 Warnings: modules

### W0301 dynamic-require

*a require whose name is not a literal string*

`luna build` finds modules by the literal names given to `require`: a
name built at run time cannot be followed, so the module is not in the
binary, and the call fails there (it works under `luna run`, which reads
files).

```lua
local name = "plugins." .. kind
local plugin = require(name)
```

Require each possible module by its name, and choose between them:

```lua
local plugins = {csv = require("plugins.csv"), json = require("plugins.json")}
local plugin = plugins[kind]
```

## W04 Warnings: `luna build`

### W0401 lint-warnings

*the program has warning-level lints*

Before compiling, `luna build` lints the program and counts the lints at
the warning level (`suspicious`, `style`, `complexity`, `perf`…). They do
not stop the build; `luna lint` lists them.

```lua
local unused = 1 -- L3001 unused-local
```

```lua
-- remove it, or name it _unused
```

## W09 Warnings: `luna fmt`

### W0901 editorconfig-differs

*an .editorconfig luna did not write says another style*

luna writes `.editorconfig` from `Luna.toml`'s `[fmt]` so editors format
as `luna fmt` does, but this project has one of its own (without luna's
header), and some of its Lua keys differ: editors may undo what
`luna fmt` writes. Put the style in `[fmt]` and remove the file (luna
writes its own), or make its keys agree.

```lua
-- .editorconfig (not luna's):  [*.lua] indent_size = 4
-- Luna.toml:                   [fmt] nothing (2 spaces)
```

```lua
-- Luna.toml:  [fmt] indent_size = 4   (and luna writes .editorconfig)
```

### W0902 changed-while-formatting

*a file changed between luna reading it and writing it: it is left as it is*

luna writes a formatted file only if it still holds what luna read: here
it changed in between (an editor saved it), and writing would lose that
change. Run `luna fmt` again.

```lua
-- luna fmt   (while the editor saves src/main.lua)
```

```lua
-- luna fmt   (again, once the file is saved)
```

## W11 

### W1101 build-script-warning

*build.lua reported a problem and went on*

The script called `build.warn(message)`. The build goes on; the message
shows where the script said it.

```lua
-- build.lua
local build = require("@std.build")
build.warn("the table is empty")
```

Fix what the message says, or remove the call if it is not a problem.

### W1102 build-editor-copy-skipped

*the editor's copy of what build.lua made was not written*

luna keeps a copy of the modules and files `build.lua` made in
`.luna/build/`, so the editor, `luna lint` and `luna doc` can read them.
When `.luna`, or `.luna/build`, is a link (or a file), luna does not empty
or write it: the link could lead anywhere, and a project you cloned may have
committed it. The build itself is not affected.

```lua
-- .luna is a link to ~/elsewhere (ln -s ~/elsewhere .luna): the copy is
-- not written, and `require("version")` in the editor has no types
local build = require("@std.build")
build.module("version", "return 1")
```

Remove the link (`rm .luna`) if you want the editor's copy; the next
command writes it.

## W12 

### W1201 tidy-dynamic-require

*luna tidy kept dependencies: the code requires by a name it cannot read*

`luna tidy` removes a dependency that nothing requires. It finds what the code
requires on its compiled form, by literal names (`require("json")`, and
`pcall(require, "json")` for an optional one). A `require(name)`, a
`local r = require` or an `xpcall(require, …)` can load any module, so
while the code has one, tidy removes nothing: it lists the dependencies it
would have removed as kept, and the places.

```lua
local name = "json"
local json = require(name)
```

Require by a literal name where you can, or remove the dependency yourself
(`Luna.toml`, then `luna tidy`).

## W13 

### W1301 repl-history-unwritable

*the REPL's history cannot be written: this session's entries are not kept*

The REPL keeps what you type in `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), one entry
at a time as you go. The file or its directory cannot be written (a read-only disk, a file that is
in the way, a directory that belongs to somebody else), so this session's entries stay in memory and are
lost when it ends. luna says so once and goes on.

```lua
-- shell: chmod -w ~/.local/state/luna && luna repl
```

Make the directory writable, or point `XDG_STATE_HOME` to one that is. The REPL never stops because of its
history.

### W1302 repl-native-modules

*the project's native modules cannot be required in the REPL*

The project's `build.lua` makes modules written in C. luna links such modules into a program and loads no
shared object, so a REPL (a program that does not know them) cannot `require` them. luna says so once, at
the start, and goes on: everything else of the project is there.

```lua
-- build.lua: build.native("fast", { ... })
```

To use a native module, run the code in a program that links it: `luna run`, `luna test` or `luna build`.

# Spec: `@std.template`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-template`).

## Objective

Text and HTML templates written in Lua itself (`<% %>` tags): no second
language to learn, HTML escaped by default, compiled once to Lua
functions — and as friendly to LuaLS as templates can be: typed inputs,
typos caught when compiling, errors that point at the template's line.

## API

`page.lt`:

```
<%
---@param title string
---@param items {name: string, price: number}[]
layout("base.lt", {title = title})
%>
<h1><%= title %></h1>
<ul>
<% for _, item in ipairs(items) do -%>
  <li><%= item.name %>: <%= fmt.number(item.price, {decimals = 2}) %></li>
<% end -%>
</ul>
```

```lua
local template = require("@std.template")

local page = assert(template.compile_file("views/page.lt", {helpers = {fmt = require("@std.fmt")}}))
print(page({title = "Menu", items = {{name = "Tea", price = 2.5}}}))

---@type fun(data: {name: string}): string
local hello = assert(template.compile("Hello, <%= name %>!"))
hello({name = "<b>world</b>"})   --> "Hello, &lt;b&gt;world&lt;/b&gt;!"
```

### Syntax

| Tag | Meaning |
|---|---|
| `<%= expr %>` | The value of `expr`, HTML-escaped (`nil` prints nothing) |
| `<%- expr %>` | The value, raw |
| `<% code %>` | Lua code (loops, conditions, locals) |
| `-%>` | Closes a tag and drops the line break that follows it |
| `<%# comment %>` | Nothing |
| `<%%` | A literal `<%` |

### Functions

| Function | Result |
|---|---|
| `template.compile(source, opts?)` | A function `render(data) → string`, or `nil, message, "invalid"` (syntax errors and unknown names with `name:line`) |
| `template.compile_file(path, opts?)` | Reads with `@std.fs` and compiles; the file's path is the template's name |
| `template.render(source, data, opts?)` | Compiles (cached by source) and renders |
| `template.to_lua(source, opts?)` | The Lua module a template compiles to (annotated; for reading and for `luna lsp`) |

Options: `name` (for errors; default `"template"`), `escape` (replace the
escaping function, e.g. for non-HTML output), `helpers` (extra names
visible in the template), `loader` (`function(name) → source` for
`include` and `layout`; default: files relative to the including
template, through `@std.fs` — pass an `@std.embed` file system's `read`
for embedded templates).

### Inside a template

Visible names: the declared inputs (or every field of `data` when the
template declares none), the helpers `include(name, data?)` (renders
another template inline), `layout(name, data?)` (renders this template
inside `name`, where it is `content`), `escape(s)`, `raw(s)`, the `opts.helpers`, and
the safe parts of the standard library: `ipairs`, `pairs`, `next`,
`select`, `tostring`, `tonumber`, `type`, `error`, `assert`, `pcall`,
`unpack`, `string`, `table`, `math`, `os.date`, `os.time`. There is no
`require`: modules come in through `opts.helpers`. Names are looked up
in that order: data first, then helpers, the template functions and the
standard library.

## LuaLS friendliness (from the map, decision 10)

- **Typed inputs.** A template declares its inputs with LuaLS
  annotations in its first code block (`---@param name type`). The
  generated code types the data with an inline cast,
  `local _d = _d0 --[[@as {name: type, …} ]]`, and each input is a
  local, so code in the template uses plain names and LuaLS knows their
  types (a misspelled field of a typed input is a LuaLS warning).
- **Unknown names fail when compiling.** With declared inputs, any other
  global name is a compile error, `page.lt:7: unknown name 'tilte'`,
  found on the compiled bytecode (the reads and writes of globals), not
  at render time. Without declarations, names resolve to `data`'s fields
  at render time, and a missing one is `nil`.
- **Lines 1:1.** Each template line compiles to exactly one Lua line, so
  runtime errors say `page.lt:12: attempt to index a nil value`, and
  `luna lsp` can map LuaLS's diagnostics back without source maps.
- **Typed call sites.** Templates in `.lua` files are typed by the
  caller (`---@type fun(data: T): string`), so LuaLS checks every call.
- **`template.to_lua`** returns the annotated module: what `luna lsp`
  hands LuaLS as a virtual document for completion and diagnostics inside
  `.lt` files.
- **Helpers** are declared next to the inputs, `---@helper name type`:
  typed locals in the chunk, and a compile error when `opts.helpers`
  does not give one (decision 14). The template functions are a class,
  `std.template.env` (`template_env.lua`), whose fields a template with
  declared inputs gets as typed locals.
- Template files use the `.lt` extension (a convention: any name works).

## Behavior

- Output is built in a buffer (no quadratic concatenation); values go
  through `tostring`, and `nil` prints nothing.
- Escaping covers `&`, `<`, `>`, `"`, `'`; `raw` and `<%-` are the only
  ways out.
- Templates are code: they run with the data and helpers given, not the
  program's globals, but they are trusted like any Lua file (no
  sandbox against hostile templates).
- `include` and `layout` detect cycles and raise with the chain of names.

## Technical design

Mixed module. The compiler (Lua) turns the template into Lua source with
one output line per template line and loads it with the chunkname
`@<name>`, in an environment with the visible names. A small native core
(`@std.template.native`) lists the global names a compiled chunk reads
and writes, with their lines (Lua 5.1 bytecode: `GETGLOBAL`/`SETGLOBAL`,
the technique of `luna build`'s `require` detection), so unknown names
are found at compile time in `luna run` and in binaries alike.

## Testing strategy

`tests/std/template_test.lua`: every tag; escaping (all five characters,
`nil`, numbers, int64); `-%>` whitespace control; declared inputs and the
annotated output of `to_lua` (compared to an expected module);
unknown-name errors with lines; runtime errors with the template's line;
includes and layouts through a loader, files and an `@std.embed` file
system, cycles; linear time (100 000 items take about ten times what
10 000 take). Runs as a binary on the three targets.

## Success criteria

1. A typo in a template with declared inputs never reaches render time.
2. Every runtime error names the template file and line.

## Decisions

1. Embedded Lua with `<% %>` tags (user's choice over a Jinja-like language).
2. Escaping is in the module (five characters): templates do not depend
   on `@std.html` (lexbor) and binaries with templates stay small. (The map
   listed `std-html` as a dependency; it is not one.)
3. `<%=` escapes and `<%-` is raw (not the opposite, as in
   EJS's `<%-`): the safe form is the short, common one.
4. No `require` inside templates: `luna build` cannot see what a
   template (a string at build time) requires, so a module would be
   missing from a binary, and a non-literal `require` in the module would
   warn in every program that uses it. Modules are given through
   `opts.helpers`, which works the same in `luna run` and in binaries.
5. The environment is per render: a table whose lookups go to the data,
   then `opts.helpers`, then `include`/`layout`/`escape`/`raw`, then the
   standard library subset. Assignments to globals stay in that table
   (they never reach `data`). The compiled chunk is shared and its
   environment is set for each render and restored afterwards, also when
   the render raises.
6. A tag is closed by the first `%>` (a `%>` inside a Lua
   string in a tag ends it). A tag's code that ends in a line comment is
   rewritten as a long comment, so the code after the tag on the same
   line still runs: `<% -- note %>text`.
7. `include(name, data?)` writes the other template's output at that
   point; without `data` it gets the including template's data.
   `layout(name, data?)` renders the template's output inside `name` as
   `content` (a raw value: `<%= content %>` does not escape it); without
   `data` the layout gets the page's data; layouts can have layouts; a
   second `layout` call raises. Names are relative to the including
   template's directory, through `opts.loader` (default `fs.read`); with
   `@std.embed`, `loader = function(name) return files:read(name) end`.
   A cycle (a template already being rendered) raises with the chain,
   `include cycle: a -> b -> a`; recursive templates are written with a
   helper function instead.
8. `template.render` caches compiled templates by options table (weak
   keys) and source.
9. The speed test checks linear growth instead of a fixed time budget:
   the std tests also run under qemu, which is several times slower.
10. Declarations: the `---@param name type` lines (`name?` for an
    optional input; a description goes after `#`) and `---@helper name
    type` lines of the template's first `<% %>` block, wherever it is.
    With inputs declared, the template functions, the declared helpers
    and the inputs, in that order (an input shadows the others), become
    typed locals on the chunk's first line (lines stay 1:1); the
    declaration lines become plain comments (`-- @param`, the same
    length), so LuaLS reads no annotation of nothing. Inputs are not
    checked at render time: a missing one is `nil`, as LuaLS's types are
    for the editor. A template without declarations is a chunk of
    globals, its data first (the lookup order above).
11. With declarations, `luna` reads the chunk's global names
    (`GETGLOBAL`/`SETGLOBAL`, nested functions included) from its
    bytecode with the native core (`@std.template.native`'s `globals`).
    A name that is not an input, a helper of `opts.helpers`, a template
    function or in the standard library subset is
    `name:line: unknown name 'x'`. Any global assignment is
    `name:line: assignment to global 'x' (declare it with local)`. The
    first one by line is reported. Templates without declarations are
    not checked (their names come from the data).
12. `to_lua` returns the same code `compile` loads (one piece per tag,
    separated by spaces, none at the end of a line), so what LuaLS sees
    is what runs. The translator (`internal/translate.lua`) gives it as
    pieces of the source too, for `luna lsp` (internals/specs/luna-lsp.md):
    the code inside tags keeps its own text, so every position maps
    back. It is plain string handling for Lua 5.1 and LuaLS's 5.5, with
    its own quoting (5.1's and 5.4's `%q` differ on control characters).
13. The template functions' stub is `src/std/template/template_env.lua`
    (`---@meta`): a class, `std.template.env`, not globals, so the
    installed library (LuaLS's view of @std) declares no `include` or
    `raw` for ordinary Lua files.
14. `---@helper name type` (the user, 2026-10-30, for `luna lsp`): a
    template that uses a helper says so, the editor knows its type, and
    `compile` refuses a declared helper that `opts.helpers` lacks
    (`page.lt:3: helper 'fmt' is not given (opts.helpers)`).

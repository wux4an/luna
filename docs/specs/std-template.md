# Spec: `@std.template`

Status: **draft**. Map: [`tasks/std-2-text.md`](../../tasks/std-2-text.md)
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

local page = assert(template.compile_file("views/page.lt"))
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
`select`, `tostring`, `tonumber`, `type`, `string`, `table`, `math`,
`os.date`, `os.time`, and `@std` modules required inside the template.

## LuaLS friendliness (from the map, decision 10)

- **Typed inputs.** A template declares its inputs with LuaLS
  annotations in its first code block (`---@param name type`). The
  compiled function is annotated `---@param data {name: type, …}`, and
  each input is a local, so code in the template uses plain names.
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
- **Helpers** have a `---@meta` stub (`template_env.lua`) for completion
  inside `<% %>` blocks.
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
includes and layouts through a loader and through an `@std.embed` file
system, cycles; a large template's speed (100 000 items under a time
budget). Runs as a binary on the three targets.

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

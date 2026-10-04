# Spec: `@std.xml`

Status: **draft**. Map: [`tasks/std-2-text.md`](../../tasks/std-2-text.md)
(id `std-xml`).

## Objective

XML for feeds, SVG, office files, SOAP and configuration: a tree for
small documents, a streaming (SAX) parser for huge ones, simple path
queries, and writing — safe by default against the classic XML attacks.

## API

```lua
local xml = require("@std.xml")

local doc = assert(xml.decode(feed))
for _, item in ipairs(xml.find_all(doc, "//item")) do
    print(xml.find(item, "title"):text(), xml.find(item, "link/@href"))
end

local parser = xml.parser({
    start = function(name, attrs) end,
    finish = function(name) end,
    text = function(s) end,
})
for chunk in chunks do assert(parser:feed(chunk)) end
assert(parser:close())

print(xml.encode({tag = "svg", attrs = {width = "10"}, {tag = "rect", attrs = {x = "1"}}}, {pretty = true}))
```

### Tree

`xml.decode(text, opts?)` → the root element, or `nil, message,
"invalid"` with line and column. An element is a table:
`{tag = "name", attrs = {name = value}, [1] = child, [2] = child…}`, where
children are elements and strings (text). Methods (through a metatable):
`el:text()` (all descendant text), `el:children(tag?)` (child elements).
Options: `whitespace` (keep whitespace-only text; default false),
`namespaces` (tags as `"{uri}local"`, `xmlns` attributes consumed;
default false: names as written, `prefix:local`), `comments` (keep
comments as `{comment = "…"}`).

### Queries

`xml.find(node, path)` → the first match; `xml.find_all(node, path)` →
all. A path is a small XPath subset: steps separated by `/`, `//` for
descendants, `*`, `..`, predicates `[@attr]`, `[@attr='v']`, `[n]`
(1-based), and a final `@attr` (an attribute value) or `text()`.

### Streaming

`xml.parser(handlers, opts?)` → a parser with `feed(chunk)` and `close()`
(each returns `true` or `nil, message, "invalid"`). Handlers: `start(tag,
attrs)`, `finish(tag)`, `text(s)` (merged runs of character data),
`comment(s)`, `pi(target, data)`, `doctype(name)`.

### Writing

`xml.encode(element, opts?)` → text; attributes sorted, `&<>"'` escaped,
`opts.pretty` (indentation), `opts.declaration` (`<?xml version="1.0"
encoding="UTF-8"?>`). `xml.escape(s)` for hand-written XML.

## Behavior

- Input encodings: UTF-8, UTF-16 (with BOM), ISO-8859-1 and US-ASCII
  (expat's); output strings are UTF-8.
- **Safe by default:** external entities and DTDs are never loaded;
  internal entities expand with expat's amplification limits (billion
  laughs fails as `invalid`); no network or file access ever.
- Well-formedness errors are `invalid` with line and column; there is no
  DTD or schema validation.

## Technical design

Mixed module over **expat** 2.8 (MIT), fetched through
`scripts/deps.lock`: the core runs the parser and calls back into Lua
with batched events; the tree builder, queries and writer are Lua.

## Testing strategy

`tests/std/xml_test.lua`: trees of documents with every node kind,
namespaces both ways, whitespace rules; a selection of the W3C XML
conformance suite (well-formed and not-well-formed, adapted); queries
over a fixed document (every path feature); streaming a large generated
document in uneven chunks with constant memory; billion-laughs and
external-entity documents rejected; encode/decode round trips; UTF-16
input. Runs as a binary on the three targets.

## Success criteria

1. Hostile documents (entity expansion, external entities) never consume
   unbounded memory or touch the file system.

## Decisions

1. expat (decision form), with its attack protections on and external
   entities off (map review).
2. Elements are plain tables (tag, attrs, children in the array part):
   easy to build by hand for `encode` and to walk with `ipairs`.

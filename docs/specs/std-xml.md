# Spec: `@std.xml`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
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
`comment(s)`, `pi(target, data)`, `doctype(name)`. Options: `namespaces`.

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
3. expat 2.8.5 is fetched, never patched. Its configuration is
   `src/std/xml/expat_config.h` (installed by the lock's `overlay`):
   getrandom for the hash salt, internal DTDs and general entities with
   expat's amplification limits (`XML_DTD`, `XML_GE`), namespaces. Only
   the parser's sources are installed; `xcsinc.c`, which `xmlparse.c`
   #includes and which does not compile alone, goes to
   `deps/expat/included/`, an include path that is never compiled (a
   general rule of the build, see AGENTS.md).
4. No external entity handler is installed and parameter entities are
   never parsed: external entities and DTDs are not loaded (a reference
   to one is skipped). Billion laughs fails with expat's "limit on input
   amplification factor" error.
5. The core batches events per `feed` (kind, then values, in one list)
   and merges character data, so Lua is called once per chunk, not per
   event; streaming handlers run after expat has read the chunk. The
   events before an error are delivered, then `feed` fails; a failed
   parser keeps failing with the same message.
6. Names with `namespaces` are `"{uri}local"`; unprefixed attributes have
   no namespace (as XML Namespaces says) and stay `local`; `xmlns`
   attributes are consumed.
7. Paths: a leading `/` matches the element itself (`/rss/channel`), a
   leading `//` searches it and its descendants, `[n]` counts among a
   step's matches for each context (XPath's rule), `text()` gives each
   matched element's own text (its direct text children, joined), and
   matches come in document order without duplicates. An invalid path
   raises (it is a programming error).
8. Writing: attributes sorted; `&<>"'` escaped in attributes plus TAB,
   LF and CR as character references (so they survive attribute
   normalization); `&<>` in text. `pretty` indents only elements whose
   children are all elements: mixed content is written as is, so text
   never changes. Names are checked (XML name characters, or
   `"{uri}local"`); a cycle, a comment with `--` and other child types
   raise.
9. Trees, queries and writing walk with explicit stacks: a document
   nested deeper than Lua's call limit still works.
10. The W3C suite: James Clark's xmltest, fetched at `20130923` into
    `build/testdata/xmltest/`. Every standalone valid document (120) must
    give its canonical output, computed from the streaming parser
    (attributes sorted, PIs kept); 4 outputs are Clark's second form
    (with NOTATION declarations, which the parser does not report): those
    documents must parse, their output is not compared. Every not
    well-formed one (186) must be rejected.
11. Size: a binary that parses XML is about 445 KB.

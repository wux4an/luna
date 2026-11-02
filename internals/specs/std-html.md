# Spec: `@std.html`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-html`).

## Objective

HTML as browsers see it: escaping for safe output, decoding of every
character reference, and a parser that builds the same tree a browser
builds from real-world (broken) HTML, with CSS selectors to find things
and methods to change and serialize the document — scraping and
rewriting without a browser.

## API

```lua
local html = require("@std.html")

html.escape([[<a href="x">Tom & "Jerry"</a>]])
--> "&lt;a href=&quot;x&quot;&gt;Tom &amp; &quot;Jerry&quot;&lt;/a&gt;"
html.unescape("caf&eacute; &#x1F319; &amp;")        --> "café 🌙 &"

local doc = html.parse(page)                          -- never fails: HTML has no syntax errors
for _, a in ipairs(doc:select("article a[href]")) do
    print(a:attr("href"), a:text())
end
local title = doc:select_one("h1")
title:set_text("New title")
doc:select_one("#ads"):remove()
print(doc:html())                                     -- the changed document
```

### Functions

| Function | Result |
|---|---|
| `html.escape(s)` | `&`, `<`, `>`, `"`, `'` escaped (safe in text and in quoted attributes) |
| `html.unescape(s)` | Every named and numeric character reference decoded with HTML5's rules |
| `html.parse(text)` | A document (full HTML5 tree construction: implied `<html>`, `<head>`, `<body>`, misnested tags fixed as browsers do) |
| `html.fragment(text, context?)` | The nodes of a fragment parsed as inside `context` (default `"body"`) |

### Nodes

Documents, elements, text and comments are nodes:

| Member | Result |
|---|---|
| `node.type` | `"document"`, `"element"`, `"text"`, `"comment"`, `"doctype"` |
| `node.tag` | Lowercase tag name of an element |
| `node.namespace` | An element's namespace: `"html"`, `"svg"` or `"math"` |
| `node:doctype()` | A doctype's `{name, public_id, system_id}`, or `nil` |
| `node:attr(name)`, `node:attrs()` | One attribute (or `nil`), all as a table |
| `node:text()` | The text content (all descendant text) |
| `node:html()`, `node:inner_html()` | Serialized outer/inner HTML |
| `node:children()`, `node:parent()`, `node:next()`, `node:previous()` | Navigation (`children` returns a list of every child node: elements, text, comments, doctypes) |
| `node:select(css)`, `node:select_one(css)` | Descendants matching a CSS selector (Selectors Level 4 as lexbor supports: type, class, id, attribute operators, combinators, `:not`, `:is`, `:has`, `:nth-child`…); an invalid selector raises |
| `node:set_attr(name, value)`, `node:remove_attr(name)`, `node:set_text(s)`, `node:set_inner_html(s)` | Changes |
| `node:append(x)`, `node:prepend(x)`, `node:before(x)`, `node:after(x)`, `node:replace(x)` | Insert HTML text or a node |
| `node:remove()` | Detaches the node (it can be inserted again) |

## Behavior

- Parsing never fails: like a browser, every input gives a tree. Input is
  UTF-8 (other encodings: convert first).
- Nodes stay valid as long as their document is reachable; a removed node
  belongs to its document until inserted again or collected.
- Serialization follows the HTML5 fragment serialization algorithm.

## Technical design

Mixed module over **lexbor** (Apache-2.0), fetched through
`scripts/deps.lock`: only its `core`, `dom`, `ns`, `tag`, `html`, `css`
and `selectors` modules (and the POSIX port) are installed and compiled.
A document is a userdata owning the lexbor document; a node userdata
holds the lexbor node and a reference to its document. `escape` is Lua;
`unescape` uses lexbor's character-reference tables.

lexbor keeps its sources in subdirectories (`lexbor/core/…`): the
build compiles every `.c` under `deps/<lib>/` recursively (xmake, the
bootstrap and `luna build` alike), with `deps/lexbor/` as the include
path, as for every module.

## Testing strategy

`tests/std/html_test.lua`: escape/unescape of every class of reference
(named with and without `;`, numeric, invalid code points as HTML5
specifies); html5lib's tree-construction corpus (fetched, see the
decisions) dumped in its own tree format; selectors over a fixed
document; every change method followed by serialization; fragments;
node lifetimes across collections. Runs as a binary on the three
targets.

## Success criteria

1. The html5lib tree-construction cases give the expected trees (1480
   documents; the exclusions are listed in the decisions).

## Decisions

1. lexbor (user's choice): HTML5 tree construction and CSS selectors are
   too large to do robustly in Lua.
2. The DOM lives in lexbor (userdata nodes), not in Lua tables: selectors
   and changes work on the real tree, and big documents stay compact.
3. html5lib's corpus is fetched at commit `9329e646`, the last one with
   `tree-construction/` (later moved to web-platform-tests), into
   `build/testdata/`. The test runs every document case except those
   with scripting on, document fragments or `<template>` (lexbor's
   template contents are a separate fragment the dump does not walk),
   and one case where lexbor 3.0.0 deviates from the spec (a formatting
   tag behind a marker: `<nobr><table><marquee></table><nobr>`), named in
   the test with the reason.
4. `unescape` parses the text as the content of a `<textarea>` (RCDATA:
   references decoded, markup kept as text) and drops nothing else: the
   leading newline a `<textarea>` would eat is preserved.
5. Changes detach the nodes they take out of the tree (`set_text`,
   `set_inner_html`, `replace`, `remove`) instead of destroying them: a
   Lua reference to an old node stays valid. Every node userdata is cached
   per lexbor node (weak table), so the same node is always the same
   value, and keeps its document alive; the document frees lexbor when
   it is collected.
6. Nodes move only within their document; inserting a node of another
   document, or a node into itself or its descendants, raises.
7. One CSS parser and selectors engine per document, cleaned after each
   use; a selector list is freed with `lxb_css_selector_list_destroy_chain`
   (its memory belongs to the parser). `select_one` stops at the first
   match.
8. The build runs `deps.prepare()` (fetch and generators) in the luna
   target's `on_load`, before it lists per-module include paths: xmake
   does not order `on_load` between targets, and lexbor's directories
   must exist when they are listed.
9. Size: a binary using `@std.html` is about 1.1 MB (hello world: about
   260 KB); only the lexbor modules listed above are linked.

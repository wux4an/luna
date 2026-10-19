# Spec: `@std.mime`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-mime`).

## Objective

Media types: from a file name to its `Content-Type` and back, and
parsing/formatting of `Content-Type` headers — the table every web server
and static site needs, complete and current.

## API

```lua
local mime = require("@std.mime")

mime.type("index.html")              --> "text/html"
mime.type("photo.JPG")               --> "image/jpeg"
mime.extension("application/json")   --> "json"
mime.content_type("style.css")       --> "text/css; charset=utf-8"
local t = assert(mime.parse('text/plain; charset="UTF-8"'))
print(t.type, t.subtype, t.params.charset)   --> text plain UTF-8
mime.format({type = "text", subtype = "html", params = {charset = "utf-8"}})
```

| Function | Result |
|---|---|
| `mime.type(path_or_ext)` | The media type of an extension or file name (case-insensitive), or `nil` |
| `mime.extension(type)` | The preferred extension (without dot), or `nil` |
| `mime.extensions(type)` | Every extension, preferred first |
| `mime.charset(type)` | The default charset (`"UTF-8"` for text and JSON types), or `nil` |
| `mime.content_type(path_or_type)` | A full header value with the charset when the type has one |
| `mime.compressible(type)` | Whether compressing it helps (from mime-db) |
| `mime.parse(value)` | `{type, subtype, params}` (type, subtype and parameter names lowercase; quoted values unquoted), or `nil, message, "invalid"` (RFC 9110 syntax) |
| `mime.format(t)` | A header value; values that need it are quoted |

## Behavior

- An extension that several types claim maps to the type with the
  highest mime-score (RFC 6838 facet, source, top-level type, length), as
  the `mime-types` package 3.x does: `mp4` is `video/mp4`, `xml`
  `application/xml`, `js` `text/javascript`.
- Lookups never fail: unknown extensions and types give `nil`.

## Technical design

Mixed module: the table is generated at build time from **mime-db**
(jshttp, MIT) `db.json`, fetched through `scripts/deps.lock`, into a C
header (sorted arrays, binary search), like `@std.utf8`'s Unicode tables;
`mime.lua` is the API and the header parser.

## Testing strategy

`tests/std/mime_test.lua`: common extensions (html, css, js, json, png,
svg, wasm, woff2, mp4…), conflicting extensions resolved as `mime-types`
does, case-insensitivity, paths with directories and several dots; RFC
9110 `Content-Type` examples, quoting and escaping both ways; malformed
headers. Runs as a binary on the three targets.

## Success criteria

1. The same answers as the `mime-types` npm package for every extension
   in mime-db (checked once with a generated list, recorded).

## Decisions

1. mime-db, generated at build time (user's choice over a hand-made
   list): complete and updated by changing the lock.
2. mime-types 3.x's mime-score, not its older source ranking: it is what
   the package does today. On a tie the later type of `db.json` wins, as
   in the package's loop.
3. The table holds the types that have extensions, a charset or a
   compressible flag (1555 of mime-db's 2522); the others would answer
   `nil` anyway. `mime.db_version` is the mime-db version.
4. `mime.parse` rejects a repeated parameter; `mime.format` sorts
   parameters and quotes values that are not tokens.
5. Checked once against mime-types 3.0.2 with mime-db 1.54.0 (Node, in a
   container): every extension's type and every type's extension,
   charset and content type, 8805 answers, no difference.

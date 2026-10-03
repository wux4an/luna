# Spec: `@std` round 2 — text and formats (capability map)

Status: **draft** (map under review; module specs not written yet). Index:
[`std-maps.md`](std-maps.md).

## Objective

Read and write every text format a program meets (configuration, data
exchange, documents, templates) and work with text comfortably, so that no
Luna program needs a third-party parser.

## Capability map

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `std-text` | split, trim, pad, wrap/dedent, case styles, slug, truncate, levenshtein, unified line diff | std-utf8 | L |
| `std-fmt` | printf with `%q`/`%v` for any value, sizes, durations, numbers with separators, ordinals, plurals, text tables | std-utf8, std-text | L |
| `std-inspect` | Readable, cycle-safe dump of any value (depth limit, sorted keys, colors on a terminal) | std-fmt | L |
| `std-semver` | SemVer 2.0: parse, compare, ranges (`^`, `~`, `>=`, `\|\|`), increment, `max_satisfying` | — | L |
| `std-csv` | RFC 4180 read/write, streaming rows, headers to records, custom delimiters | std-fs | L |
| `std-ini` | INI read/write, sections, comments kept on round-trip | — | L |
| `std-dotenv` | Parse `.env` (quotes, escapes, `export`, `${VAR}` expansion), load into the environment | std-env | L |
| `std-yaml` | YAML 1.2 decode/encode, multi-document, anchors and aliases | std-int64 | N (libyaml) |
| `std-xml` | Streaming (SAX) and tree parsing, encoding, namespaces, entities, simple XPath-like queries | — | M (expat) |
| `std-html` | Escape/unescape (all entities), tolerant HTML5 parser to a tree, CSS selectors, rewriter | std-text | L |
| `std-markdown` | CommonMark + GFM to HTML, and a token stream | — | N (md4c) |
| `std-template` | `{{ value \| filter }}`, `if`, `for`, includes, layouts; HTML auto-escaping; compiled to Lua functions | std-html | L |
| `std-mime` | Media types by extension and back; parse/format `Content-Type` | — | L |
| `std-shlex` | Shell-like split and safe quoting | — | L |
| `std-frontmatter` | YAML/TOML front matter extraction | std-yaml | L |
| `std-toml-encode` | `toml.encode` | — | M (extends `@std.toml`) |
| `std-json-plus` | JSONC/JSON5 decoding, JSON Lines read/write, streaming decode of huge files | std-fs | M (extends `@std.json`) |

Build order: text, semver, mime, shlex, ini → fmt → inspect, csv, dotenv,
html → template → yaml, xml, markdown → frontmatter, toml/json additions.

## Decisions (from the decision form)

1. `xml` parses with **expat** (MIT); `yaml` with **libyaml** (MIT);
   `markdown` with **md4c** (MIT). All three fetched through
   `scripts/deps.lock`.
2. `msgpack`/`cbor`: not in this round (not selected).
3. `markdown` is the base of `luna doc` and of the documentation site.

## Assumptions (to settle in the module specs)

1. Every decoder returns `nil, message, "invalid"` with a position (line
   and column) on malformed input, as `json` and `toml` do.
2. Encoders produce deterministic output (sorted keys unless an order is
   given), so generated files diff cleanly.
3. `template` escapes HTML by default; raw output is explicit
   (`{{ value | raw }}`).
4. The HTML parser follows the HTML5 tree-building rules closely enough
   for scraping and rewriting; it is not a browser engine.

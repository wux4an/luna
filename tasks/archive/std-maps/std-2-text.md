# Spec: `@std` round 2 — text and formats (capability map)

Status: **done**; module specs in `internals/specs/std-<name>.md`, plan in
[`plan.md`](../std-round-2/plan.md). Index: [`std-maps.md`](../../std-maps.md).

## Objective

Read and write every text format a program meets (configuration, data
exchange, documents, templates) and work with text comfortably, so that no
Luna program needs a third-party parser.

## Capability map

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `std-text` | split, trim, pad, wrap/dedent, case styles, slug, levenshtein, unified line diff (width and truncation come from `utf8`) | std-utf8 | L |
| `std-fmt` | printf with `%q`/`%v` for any value, sizes, durations, numbers with separators, ordinals, plurals, text tables; `fmt.inspect`: readable, cycle-safe dump of any value (depth limit, sorted keys, colors on a terminal) | std-utf8, std-text | L |
| `std-semver` | SemVer 2.0: parse, compare, ranges (`^`, `~`, `>=`, `\|\|`), increment, `max_satisfying` | — | L |
| `std-csv` | RFC 4180 read/write, streaming rows, headers to records, custom delimiters | std-fs | L |
| `std-ini` | INI read/write, sections, comments kept on round-trip | — | L |
| `std-dotenv` | Parse `.env` (quotes, escapes, `export`, `${VAR}` expansion), load into the environment | std-env | L |
| `std-yaml` | YAML 1.2 decode/encode, multi-document, anchors and aliases; libyaml's events with the 1.2 Core Schema resolved by luna | std-int64 | N (libyaml) |
| `std-xml` | Streaming (SAX) and tree parsing, encoding, namespaces, entities (external ones off), simple XPath-like queries | — | M (expat) |
| `std-html` | Escape/unescape (all entities), HTML5 parser to a tree (the standard's tree construction), CSS selectors, serializer/rewriter | std-text | M (lexbor) |
| `std-markdown` | CommonMark + GFM to HTML, a token stream, and YAML/TOML front matter (`markdown.frontmatter`) | std-yaml | N (md4c) |
| `std-template` | Embedded Lua (`<% %>` tags): `<%= expr %>` escaped, `<%- expr %>` raw, `<% code %>`; includes and layouts; compiled to annotated Lua functions, LuaLS-friendly (decision 10) | — | M (a small native core) |
| `std-mime` | Media types by extension and back (table generated from mime-db); parse/format `Content-Type` | — | M (mime-db) |
| `std-shlex` | Shell-like split and safe quoting | — | L |
| `std-toml-encode` | `toml.encode` | — | M (extends `@std.toml`) |
| `std-json-plus` | JSONC decoding, JSON Lines read/write, integers beyond 2^53 as int64 (luna's own decoder) | std-fs, std-int64 | M (extends `@std.json`) |

Build order: text, semver, mime, shlex, ini → fmt → csv, dotenv → html →
template → yaml, xml → markdown → toml/json additions.

## Decisions (from the decision form)

1. `xml` parses with **expat** (MIT); `yaml` with **libyaml** (MIT);
   `markdown` with **md4c** (MIT). All three fetched through
   `scripts/deps.lock`.
4. `html` parses with **lexbor** (Apache-2.0): the HTML5 standard's tree
   construction and CSS selectors cannot be done robustly in Lua. Only the
   modules used (html, css, selectors) are fetched and compiled, and only
   binaries that use `@std.html` carry them.
5. `template` is embedded Lua with `<% %>` tags (the user's choice over a
   Jinja-like language): `<%= %>` escapes HTML, `<%- %>` is raw, `<% %>`
   runs Lua. Templates are code: they run in an environment with the
   given data and the template helpers, not the program's globals. No
   design session first (spec directly).
6. `mime` takes its table from **mime-db** (jshttp, MIT), fetched through
   `scripts/deps.lock` and generated at build time, like the Unicode
   tables.
7. Folded after the review: `inspect` into `fmt` (`%v` needs the same
   dump), `frontmatter` into `markdown`; `text` reuses `utf8`'s width and
   truncation.
8. YAML: libyaml implements YAML 1.1; luna uses its event parser and
   emitter and resolves scalars with the YAML 1.2 Core Schema itself
   (`yes`/`no`/`on` stay strings, `0o17` is octal).
9. XML is safe by default: external entities are never loaded, and
   expat's protection against entity expansion attacks stays on.
11. Changed while writing the specs (2026-10-04):
    - `template` does not depend on `html`: it has its own five-character
      escape, so templates do not link lexbor; it has a small native core
      that lists a compiled template's global names (unknown names fail at
      compile time, in binaries too).
    - `mime` is mixed: the mime-db table is generated into C.
    - `json`: JSON5 and the streaming decoder of huge documents are out
      (JSONC and JSON Lines stay); integers beyond 2^53 decode as int64,
      which needs luna's own decoder (cJSON keeps no text for numbers);
      cJSON stays the encoder.
    - `toml`: integers beyond 2^53 decode as int64; `toml.array` and
      `toml.date` markers for encoding.
    - lexbor keeps its sources in subdirectories: native modules compile
      every `.c` under `deps/<lib>/` recursively.
10. `template` is LuaLS-friendly (asked by the user):
    - A template declares its inputs with ordinary LuaLS annotations in
      its first code block (`<% ---@param title string %>`); the compiler
      turns them into `---@param data {title: string, …}` on the function
      it generates.
    - With declared inputs, only they and the helpers are visible: an
      unknown name (a typo) is a compile error with the template's file
      and line, found on the compiled bytecode as `luna build` finds
      `require`s. Without declarations, the data's fields are the names.
    - Each template line becomes exactly one line of generated Lua, so
      runtime errors point at `file.lt:line` and a future `luna lsp`
      can map diagnostics back without source maps.
    - In `.lua` files, templates in long strings are typed by the caller
      (`---@type fun(data: PageData): string`), so LuaLS checks every
      call; `template.compile` returns `fun(data: table): string`.
    - `template.to_lua(source, name)` returns the annotated Lua module: to
      read what a template becomes, and what `luna lsp` will give LuaLS
      as a virtual document (completion and diagnostics inside templates).
    - The helpers visible in templates (`escape`, `include`, `layout`…)
      have a `---@meta` stub, for completion inside `<% %>`.
    - Template files use the `.lt` extension (a convention: any name
      works).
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

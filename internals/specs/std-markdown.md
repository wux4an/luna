# Spec: `@std.markdown`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-markdown`).

## Objective

Markdown to HTML (CommonMark and GitHub's extensions) for documentation,
blogs and READMEs; a syntax tree for tools that transform documents
(`luna doc`, the documentation site); and front matter, which every
static site uses.

## API

```lua
local markdown = require("@std.markdown")

print(markdown.to_html("# Hi\n\n| a | b |\n|---|---|\n| 1 | 2 |\n"))

local meta, body = assert(markdown.frontmatter(post))
print(meta.title)                                  -- from YAML (---) or TOML (+++)
local page = markdown.to_html(body, {heading_ids = true})

local tree = markdown.parse("Some *text*")
--> {type = "document", {type = "paragraph", {type = "text", text = "Some "},
-->   {type = "emphasis", {type = "text", text = "text"}}}}
```

| Function | Result |
|---|---|
| `markdown.to_html(text, opts?)` | HTML |
| `markdown.parse(text, opts?)` | The syntax tree: nodes `{type = …, [children]…}` with attributes (`level`, `href`, `title`, `info`, `align`, `checked`…) |
| `markdown.render(tree, opts?)` | HTML from a (possibly changed) tree |
| `markdown.frontmatter(text)` | The decoded front matter, the body and the format (`"yaml"` for `---`, `"toml"` for `+++`); without front matter, `nil` and the whole text; malformed front matter is `nil, message, "invalid"` |

Options: `gfm` (tables, strikethrough, task lists, autolinks; default
true), `html` (raw HTML in the source passes through; default **false**:
it is escaped), `heading_ids` (`id` attributes from `@std.text`'s slugs,
unique per document), `hard_breaks` (newlines become `<br>`). `parse`
uses `gfm`, `html` and `hard_breaks`; `render` uses `html` and
`heading_ids`.

## Behavior

- CommonMark 0.31.2 with md4c's GitHub-flavored extensions.
- Safe by default: raw HTML is escaped and `javascript:`/`vbscript:`/
  `data:` (except images) link destinations are dropped, so rendering
  untrusted Markdown does not inject scripts; `opts.html = true` is for
  trusted documents.
- Output is deterministic; parsing never fails (Markdown has no syntax
  errors).

## Technical design

Mixed module over **md4c** 0.6 (MIT), fetched through
`scripts/deps.lock`: the core turns md4c's callbacks into the tree;
`to_html` renders that tree in Lua (one renderer for `to_html` and
`render`, so changing a tree and rendering it matches direct
rendering). Front matter uses `@std.yaml` and `@std.toml`.

## Testing strategy

`tests/std/markdown_test.lua`: the CommonMark specification examples
(every one, from the spec's `spec.txt` fetched with md4c or pinned in
`scripts/deps.lock`) and the GFM extension examples; the safe defaults
(scripts in raw HTML and links); trees for each node type; `render` of a
modified tree; front matter in both formats, absent, and malformed.
Runs as a binary on the three targets.

## Success criteria

1. Every CommonMark example passes (normalized HTML comparison, as the
   spec's runner does).

## Decisions

1. md4c (decision form); its HTML renderer is not used: one Lua renderer
   serves `to_html` and `render`.
2. Front matter is part of `markdown` (map review), decoded with `yaml`
   and `toml`; a binary that uses `markdown` links them.
3. Raw HTML is off by default (safe rendering of untrusted text).
4. md4c 0.6.0, fetched, never patched: `md4c.c` and `entity.c` (its
   named-reference table, used by the core to decode references in text
   and attributes). The core builds the tree directly as Lua tables from
   md4c's callbacks: consecutive text and references are merged into one
   `text` node; code spans, code blocks and HTML blocks are leaves with a
   `text`; inline raw HTML is an `html` node. Tight lists have no
   paragraph nodes (md4c reports none).
5. The renderer writes HTML as md4c's own renderer does (`'` as
   `&#x27;`, URLs %-encoded except `~-_.+!*(),%#@?=;:/$`, `<th
   align="…">`, task items as disabled checkboxes, `class="language-x"`
   from the info string's first word). It walks the tree with an explicit
   stack: 5000 nested blockquotes render.
6. With `html = false` (the default) md4c parses raw HTML as text
   (`MD_FLAG_NOHTML`), the renderer escapes any `html`/`html_block` node
   of a tree built by hand, and link destinations with the schemes
   `javascript:`, `vbscript:`, `file:` and `data:` become `""` (images
   may use `data:image/png|gif|jpeg|webp`). Footnotes, admonitions and
   md4c's other extensions are not enabled.
7. `heading_ids` slug the heading's plain text with `text.slug`
   (`section` when empty) and add `-1`, `-2`… to repeats.
8. Front matter: the first line is exactly `---` or `+++` (spaces after
   it allowed; a UTF-8 BOM is skipped), and it ends at the first line
   that is the same fence; an unclosed block is no front matter. An
   empty YAML block is `{}`; YAML that is not a mapping is `invalid`.
9. Tests: every example of the CommonMark 0.31.2 spec and of md4c's
   tables, strikethrough, task lists, permissive autolinks and hard
   breaks files (each with its flags; spec examples with `html = true`),
   compared after the normalization of the CommonMark runner
   (`normalize.py`, ported in the test and tested with its docstring
   cases).
10. Size: a binary that renders Markdown is about 755 KB, as it links
    `@std.yaml` and `@std.toml` for front matter.
11. The tree is built with only the open node on the Lua stack and its
    ancestors in a table (native.c): parsing never fails, however deep a
    document nests (it raised "nesting too deep" past about 8000 levels,
    Lua 5.1's limit on a C function's stack). Found by the adversarial
    review of `luna --explain`'s renderer (internals/specs/explain-render.md).

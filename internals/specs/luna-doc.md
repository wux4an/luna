# Spec: `luna doc`

Status: **implemented** (2026-11-02); plan in [`tasks/archive/doc/`](../../tasks/archive/doc/). Map: [`tasks/tools-map.md`](../../tasks/tools-map.md)
(id `luna-doc`). The prototype's (`../luna`, `internal/doc/`) look is the
starting point of the site's design.

## Objective

Documentation of Lua as good as rustdoc's: written next to the code,
checked like code, and readable everywhere it is needed. `luna doc`
turns a project's annotated Lua into:
- a static site: linked types, search, guides, source;
- an answer in the terminal (`luna doc @std.fs.read`);
- Markdown;
- JSON.

The examples in the comments are tests (`luna test` runs them), and
documentation problems are lints with codes, which show in `luna lint`
and in the editor. The same engine documents `@std` (`luna doc @std` in the
terminal) and builds luna's own documentation (its guides and @std's
reference), which `luna --tour` serves.

The prototype ran LuaLS's `--doc`, which lists classes and globals, and
rendered that through Markdown into one page per class. Here the unit is
the **module**, what `require` returns. The model is luna's own, built
inside LuaLS with its type system (no second parser), and every renderer
works from that one model.

## Commands

```
luna doc                        # the project's site, in dist/doc/ ([doc] output, -o)
luna doc --serve [--port N]     # serve it, rebuild what changed on save, reload the page
luna doc <name>                 # in the terminal: a module, a function, a type, a method
luna doc @std                   # @std's modules, in the terminal (never a site: -o, --serve are E0718)
luna --tour                     # luna's whole documentation (guides + @std's reference), served from lib/luna/docs/
luna doc <file>…                # those Lua files: in the terminal, or (-o, --serve) a site of only them
luna doc --format md|json [-o dir|-]   # Markdown (one file per module) or the model as JSON
luna doc --private              # also what is private (_name, ---@private, ---@package)
luna doc --check                # lints and doctests only: nothing written (CI)
luna doc --coverage             # how much of the public API is documented, per module
luna doc --fix                  # rewrite each `-->` of the examples with what the code gives (Documenter's fix mode)
luna doc --annotate [paths]     # write the ---@param and ---@return lines LuaLS can infer into the files
```

- **Names** in the terminal, resolved as Lua reads them:
  - `greet` is a module of the project;
  - `greet.hello` is a function or field;
  - `User:greeting` is a method;
  - `User` is a type;
  - `@std.fs.read` is @std's, and so is every name of @std written
    with its prefix. `fs.read` and `std.fs.read` keep working in a
    project (`fs.read` when it has no `fs`) as a convenience; luna's
    docs, help and errors always show `@std.fs.read`, and only a
    project's own names are written bare;
  - a name that is not found gives the nearest names
    (`did you mean greet.hello?`).

  The output is drawn with the renderer of `luna --explain`: Markdown,
  highlighted Lua, the terminal's width, colour only on a terminal. On
  a pipe it is plain Markdown.
- Exit codes: 0; 1 when a lint at `deny` fired or a doctest failed
  (`--check`, and the site is still written otherwise); 2 for usage.

## What is documented

**A module is what its file returns.** For each Lua file of the
project's modules (found as `luna run` finds them), luna documents what
`require` gives:
- the returned table's fields: functions, values, nested tables;
- the classes the module defines or returns;
- the aliases and enums of the module.

The module needs no `---@class`. Documentation is:
- **Module docs:** the comment at the top of the file (after a shebang),
  or `---@module` text.
- **Item docs:** `---` comments right above a definition, as LuaLS reads
  them.

**Public** is what the module returns, minus names that start with `_`
and items marked `---@private` or `---@package`. `--private` shows those
too, marked. A local function the module never exposes is not
documented, but it is linked when a public item's type names it.

Entry points are documented too: `src/main.lua` and the project's
binaries are shown as programs, with their file docs and the `arg` they
read when annotated. Tests are not documented.

### Doc comments

The text is CommonMark (`@std.markdown`).

- **First sentence.** It is the item's summary. Indexes, search results
  and the terminal's listing show it.
- **Intra-doc links.** `` [`fs.read`] ``, `` [`User:greeting`] ``,
  `[the reader](std.fs.file)` and `` [`#section`] `` link to the item or
  the heading. The name is resolved from the item's module, then the
  project, then @std. A link that does not resolve is a lint (L80xx,
  below).
- **Sections** a description may have, shown as headings as rustdoc
  does:
  - `# Examples` (or a lone ```lua block, which is one);
  - `# Errors`;
  - `# Raises`;
  - `# Notes`.
- **Topics.** A module's docs may group its items the way DocC's Topics
  and Elm's `@docs` do. Under a `# Topics` heading, each `##` heading
  and its list of `` [`name`] `` becomes a group of the module page's
  summary, in that order. Items that no group names go into "Other",
  sorted. Without Topics, the groups are functions, types and values.
- **Inherited docs.** A method without docs that a class has from a
  parent, or that it redefines, shows the parent's docs, marked "from
  `Parent`" (rustdoc does this for trait methods).
- **Re-exports.** A value that a module takes from another module
  (`M.read = fs.read`) is documented once, where it is defined. The
  module that re-exports it lists it under "Re-exports" with a link
  (dartdoc's canonical library).
- **Examples from files.** `---@example examples/greet.lua` shows that
  file as one of the item's examples, and it is a doctest like the
  others (Kotlin's `@sample`, Go's examples in test files).
- **luna's error convention** (internals/specs/std-conventions.md). A function
  that returns `T?, string?, string?` (named `err`/`message` and `code`)
  gets an **Errors** section by itself: "returns nil, a message and a
  code". It lists the codes its `code` return describes in backticks
  (`` `not_found`, `permission` ``).

### Annotations shown

Every annotation of LuaLS that says something to a reader:

| Annotation | Shown as |
|---|---|
| `@param name type desc`, `name?`, `...` | the signature, and a parameter table (name, type, description, optional) |
| `@return type name desc` | the signature, and a return table (named returns by name) |
| `@class Name: Parent`, `@field` (with `private`/`protected`/`package`) | a type page: fields, methods, its parents and what extends it, inherited members folded |
| `@alias`, literal unions, `@enum` | the alias's definition; an enum's or a literal union's values listed with their docs |
| `@generic T: constraint` | type parameters in the signature, linked |
| `@overload fun(...)` | one signature per form, each with its own parameters |
| `@operator add(T): T` | the type's operators, rustdoc's trait implementations: `+`, `..`, `#`, `()` |
| `@deprecated` | struck through in indexes and search, a warning box with its text (a replacement in `` [`x`] `` is linked) |
| `@see name` or a URL | "See also", linked |
| `@async` | a badge in the signature (it waits: @std.async) |
| `@nodiscard` | a badge, "the result must be used" |
| `@since 1.2.0` (luna's) | a version badge; ignored by LuaLS, read by luna |
| `@example path` (luna's) | the file shown as an example and run as a doctest |
| `@keyword len, size` (luna's) | search aliases: the item is found by these words too (rustdoc's `doc(alias)`) |
| `@version 5.1` | which Lua versions it is for, when not all |
| `@meta` files (native @std modules) | documented as the module they describe |
| `@cast`, `@diagnostic`, `@type` on locals | not shown (they are for the checker) |

**Metamethods** set on a class's metatable (`__index`, `__call`,
`__tostring`, `__eq`, `__lt`…) are listed with the operators. A
module's metatable `__call` is documented as calling the module.

### Templates (`.lt`)

Templates (internals/specs/std-template.md) are documented as **views**. Each
view shows:
- its description: the comment at the start of its first block;
- its inputs (`---@param`, typed and linked);
- its helpers (`---@helper`);
- the layout and the includes it names with literal strings, each
  linked to its page.

## The site

### Layout and design

The prototype's look, refined:
- monochrome greys, one accent colour;
- a top bar with the project, its version and the search;
- a sidebar of guides, modules, types and views;
- the content in the middle;
- the page's table of contents on the right;
- items as cards, each with its signature in a box with an accent border.

Refined means:
- IBM Plex Sans for text and JetBrains Mono for code, both under the
  OFL. They are pinned in scripts/deps.lock, subset to the characters
  of luna's languages, and shipped inside the site as woff2 (about
  150 KB), never from a CDN. `[doc] fonts = "system"` uses the
  system's fonts instead;
- light and dark themes from the system, plus a switch that is
  remembered;
- **Lua highlighted by luna's own tokenizer** at build time, with no
  JavaScript;
- an anchor and a copy button on every item, and a "source" link on
  every item;
- a phone layout, with the sidebar in a drawer;
- print styles;
- focus rings and landmarks for accessibility;
- `prefers-reduced-motion` honoured.

Pages:
- **Home:** the README, or `docs/index.md`, then the list of modules
  with their summaries.
- **Module:** its docs, then summary tables (functions, types, values),
  then each item in full.
- **Type:** its docs, fields, methods, operators, parents and children,
  and where it appears (functions that take or return it).
- **View:** a template, as above.
- **Guide:** `docs/*.md`. Front matter (`title`, `order`) sets the
  order; nested directories become sections. Guides can link to the API
  with `` [`name`] ``. `name.es.md` is the Spanish translation of
  `name.md` (decision 39).
- **Index:** every public item A–Z, and a page of every type.
- **Found in the code:** each function lists up to five of its calls in
  the project's `examples/` and `tests/`, shortest first, each a few
  lines with a link to its place (rustdoc's scraped examples).
- **Mentioned in:** each item lists the guides that link to it (DocC's
  "mentioned in").
- **Source:** each file, highlighted, with line anchors. Every item's
  "source" link goes there, or to `[doc] source` (a URL with `{path}`
  and `{line}`, e.g. a repository's blob URL).
- **Other projects' names (intersphinx, ExDoc's links to dependencies).**
  Every site writes `links.js`, an inventory of its names and their
  pages. `[doc] links = { name = "https://…/" }` lets a project link
  to another site's names; luna reads that site's inventory when it is
  given as a local file or found in a dependency's directory. luna
  carries @std's inventory itself. As a result, a link to @std is
  checked offline (`broken-doc-link`), and it points to `[doc] std_url`
  or nowhere (plain code) without it.

**For readers that are programs.** Every page also exists as Markdown
next to its HTML (`fs.html` and `fs.md`), with a "copy as Markdown"
button. The site's root has `llms.txt` (the index of pages, the
convention ExDoc and Anthropic's docs follow) and `llms-full.txt` (all
the API in one Markdown file).

The site is a directory of static files: HTML, one CSS file, one small
script, and the search index. It works opened from disk (`file://`) or
from any static host, with no CDN and nothing fetched. Every page
works without JavaScript; search and the theme switch need it.

### Search

The search index is built with the site and searched by a few hundred
lines of luna's own script.

- **Names, rustdoc's way:** `read`, `fs.read`, `User:greet`, prefixes
  and abbreviations of path segments, with ranking (exact, prefix,
  substring, then the docs' text).
- **Text:** the summaries and the guides' headings and paragraphs.
- **Signatures** (Hoogle's and sherlodoc's type search):
  - `string -> integer` finds the functions that take a string and
    return an integer;
  - `-> std.fs.file` finds the ones that give a file.

  Types are matched by polarity, inputs on one side and outputs on the
  other, in any order of parameters. `?`, unions and a class's parents
  count as near matches, and shorter signatures rank first.
- **Aliases:** an item's `@keyword` words find it too.
- **Shared and kept.** The query is in the URL (`?q=`). The page a result
  opens highlights the words searched.
- `/` focuses the search box, the arrows choose a result and Enter
  opens it.
- **The index is JavaScript, not JSON.** It is loaded by `<script>`
  tags, never by `fetch`, so the site searches when opened from
  `file://`. Zig's autodoc needs a server for that reason. For a large
  site (@std), the words of its texts are split by their first letters
  and a part is loaded when a query needs it, as Pagefind does
  (decision 20). Results show their kind, path and summary, with deprecated
  ones last and struck through.

### `--serve`

- **Server.** `luna doc --serve` builds the site in memory and serves it
  on `localhost` with @std.http (port 4242, or the next free one;
  `--port`).
- **Rebuild.** It watches the project's modules, the guides and
  `Luna.toml` (fs.watch). On a change it rebuilds the pages that changed
  and the pages that link to them.
- **Reload.** The browser reloads by server-sent events at the same
  scroll position.
- **Errors.** A build error is shown in the page, with luna's code, until
  it is fixed.

### `[doc]` in `Luna.toml`

```toml
[doc]
output = "dist/doc"          # the site's directory
title = "Greeter"            # default: [package].name
logo = "assets/logo.svg"     # shown in the top bar; also the favicon unless `favicon`
favicon = "assets/icon.png"
accent = "#4ec9b0"           # the one accent colour (light and dark derived)
fonts = "luna"               # "luna" (IBM Plex Sans, JetBrains Mono, in the site) or "system"
css = "docs/extra.css"       # appended after luna's CSS
guides = "docs"              # the guides' directory
source = "https://example.com/repo/blob/main/{path}#L{line}"
std_url = "https://…/std"    # where @std's names link
language = "en"              # the site's interface and its guides' language: en, es, pt, fr, it, ro, ca (translations: decision 39)
exclude = ["src/vendor"]     # modules left out
private = false              # as --private
links = { penlight = "https://lunarmodules.github.io/Penlight/" }   # other sites' names
examples = ["examples", "tests"]   # where calls are found ("Found in the code")
```

The schema is strict, as the rest of `Luna.toml`. The site's interface
(Search, Parameters, Returns, On this page…) is translated through
luna's catalogs (`src/i18n/`). Messages of `luna doc` itself follow
`LUNA_LANG`.

## Doctests

- **Which blocks.** Every ```lua block of a public item's docs, a
  module's docs and a guide is a test. ` ```lua no-run ` is shown but
  not run. ` ```lua should-raise ` must raise.
- **Isolation.** Each block is a program of its own (no state shared
  between blocks): it runs in the
  project, as `luna run` does, so it can `require` the project's modules
  and @std. A block that `require`s nothing gets its item's module as
  the local of its usual name (`fs` for @std.fs's docs), as the examples
  of @std are written.
- **Checks.**
  - `expr --> value` on a line checks `expr` against `value`, a Lua
    literal, with deep equality as `test.eq`.
  - `--> error: text` expects `expr` to raise with `text` in its
    message.
  - A line without `-->` only runs.
  - A literal that does not parse (`--> table: 0x…`) is not checked.
- **Hidden lines.** A line that starts with `# ` (as in rustdoc) runs
  but is not shown: the setup an example needs (`# local fs = require("@std.fs")`).
- **Omitted and partial results.** `expr --> ...` checks only that
  `expr` does not raise. In `--> error: text...`, the text before the
  `...` must be how the message starts (Elixir's doctests).
- **Kinds of block:**
  - ` ```lua no-run ` is checked by LuaLS (luna lint's lints run on it)
    but not run, as rustdoc's `no_run` is compiled and not run;
  - ` ```lua ignore ` is neither run nor checked;
  - ` ```lua should-raise ` must raise.
- **`--fix`.** `luna doc --fix` runs the examples and rewrites each
  `-->` with the value the code gives, keeping the comment's layout, as
  Documenter.jl's fix mode and luna's own `--update-snapshots` do. It
  never touches a `-->` whose code raises.
- **`luna test`** runs them: they are tests named
  `doc: <module>.<item> (block N)`, filtered and reported like the
  others, in their own process per module.
- **`luna doc --check`** runs only them and the doc lints.
- **Failures** point at the line of the comment in the source file, so
  the editor jumps there: `src/greet.lua:12`.

## Lints: the `doc` group

New lints of luna, in a new group `doc` (Clippy's `rustdoc::` lints).
Each has its code and its explanation (`luna --explain`). They run in
`luna doc`, `luna lint` and the editor (`luna lsp`), and their levels go
in `[lint.levels]`.

| Lint | Default |
|---|---|
| `broken-doc-link`: `` [`x`] `` that resolves to nothing | warn |
| `doctest-failed`: a doc example that raises or whose `-->` does not hold (luna doc and luna test only) | deny |
| `missing-doc`: a public item without docs | allow |
| `missing-param-type`: a public function's parameter without `@param` type | allow |
| `missing-return-doc`: a public function that returns values without `@return` | allow |
| `bare-url`: a URL in docs that is not a link | allow |
| `private-doc-link`: a public item's docs link to a private one | warn |
| `unknown-doc-section`: a `#` heading in an item's docs that is not one of the sections | allow |
| `missing-example`: a public function without an example | allow |
| `topics-unknown-item`: a Topics list names an item the module does not have | warn |

### `--annotate`: annotations written for you

`missing-param-type` and `missing-return-doc` carry a fix: the
`---@param name type` and `---@return type` lines LuaLS infers for a
public function (from its uses, its defaults and what it returns). The
fixes are written:
- by `luna doc --annotate`, for the project or the paths given;
- by `luna lint --fix`, as for every lint with a fix;
- in the editor, as a quick fix (luna lsp).

The fix is written above the function, after its existing docs. It
names the type LuaLS infers, written as LuaLS shows it (`string`,
`integer?`, `std.fs.file`, `fun(x: integer): string`).

What it never does:
- write a type LuaLS cannot infer (`unknown`, `any`): that parameter
  stays unannotated and its lint keeps warning;
- invent prose: it writes types and names, never descriptions;
- touch a function that already has the annotation, nor a private one.

The result is checked as `luna lint --fix` checks every fix: the file
must still compile.

`luna doc --coverage` prints, per module, the share of public items with
docs and with examples, as `cargo doc --show-coverage`.

## Inspiration (2026-10-31)

What other documentation tools do best, and what luna takes from each:

| Tool | Its best idea | In luna doc |
|---|---|---|
| rustdoc | intra-doc links, doctests with hidden lines and `no_run`, type pages with trait implementations, scraped examples, `--show-coverage`, versioned JSON | all of them: links, `# ` lines, `no-run`/`ignore`, operators and metamethods, "Found in the code", `--coverage`, `"model": 1` |
| Go (`go doc`, pkgsite) | `go doc` in the terminal, `[Name]` links, testable examples with `// Output:` | `luna doc <name>`, `` [`name`] ``, `-->` checked, `---@example` |
| Elixir (ExDoc, ExUnit.DocTest) | doctests as tests, omitted results and `...` in messages, links to dependencies' docs, cheatsheets, Markdown and `llms.txt` beside the HTML, EPUB | doctests in `luna test`, `--> ...`, `links`, `.md` pages and `llms.txt` |
| Julia (Documenter.jl) | `doctest = :fix` rewrites the expected outputs; setup blocks; filters | `luna doc --fix`; hidden lines for setup |
| Haskell Hoogle, OCaml sherlodoc | search by type, inputs and outputs by polarity, argument order ignored, short types first | the signature search |
| Swift DocC, Elm | the author curates a module's page (Topics, `@docs`); "mentioned in" backlinks | `# Topics`, "Mentioned in" |
| Dart (dartdoc) | categories, reusable doc text (`{@template}`), a canonical place for re-exported names | Topics; "Re-exports" |
| Kotlin (Dokka) | `@sample` embeds a test function as an example | `---@example path` |
| Sphinx intersphinx | each site publishes an inventory, others link to it | `links.js`, `[doc] links`, @std's inventory in luna |
| Deno, JSR | `deno doc --lint`; code blocks checked; a documentation score | the `doc` lints, `no-run` blocks checked by LuaLS, `--coverage` |
| Pagefind, Material for MkDocs | a chunked index loaded on demand; shareable searches; found words highlighted | the split index, `?q=`, highlights |
| Zig autodoc | a tiny site rendered in the browser from the sources (WASM) | not taken: it needs a server (no `file://`), and pages need JavaScript |
| Racket Scribble, Unison | examples evaluated when the docs build, so docs cannot lie | doctests, and `--fix` writes the real results |
| Lua: LDoc, LuaLS `--doc`, emmylua_doc_cli, Moonwave (Luau) | `@usage` examples, a README in the site; JSON plus a static site; Moonwave's `@within` on Docusaurus | luna documents modules (no `@within`), runs its examples and needs no Node |

Sources:
- [rustdoc scraped examples](https://doc.rust-lang.org/rustdoc/scraped-examples.html)
- [rustdoc JSON (RFC 2963)](https://rust-lang.github.io/rfcs/2963-rustdoc-json.html)
- [Go testable examples](https://go.dev/blog/examples)
- [ExDoc](https://github.com/elixir-lang/ex_doc)
- [ExUnit.DocTest](https://ex-unit.hexdocs.pm/ExUnit.DocTest.html)
- [Documenter.jl doctests](https://documenter.juliadocs.org/stable/man/doctests/)
- [sherlodoc](https://ocaml.org/p/sherlodoc/latest)
- [Swift-DocC](https://forums.swift.org/t/announcing-swift-docc/52797)
- [dartdoc directives](https://dart.googlesource.com/dartdoc/+/4d461298345722c92f7f54b3a58c9ee3250d6bc9/doc/directives.md)
- [Dokka `@sample`](https://medium.com/@rfletcher_96265/testable-samples-in-kotlin-api-docs-f7cd2da17c4f)
- [intersphinx](https://www.sphinx-doc.org/page/usage/extensions/intersphinx.html)
- [JSR score](https://jsr.io/@deno/doc/score)
- [Pagefind](https://dee.underscore.world/blog/building-pagefind-ui)
- [Zig 0.12 autodoc](https://ziglang.org/download/0.12.0/release-notes.html)
- [Scribble](https://plt.cs.northwestern.edu/pkg-build/doc/scribble/index.html)
- [Unison docs](https://unison-lang.org/docs/usage-topics/documentation)
- [LDoc](https://github.com/lunarmodules/LDoc)
- [emmylua_doc_cli](https://docs.rs/crate/emmylua_doc_cli/0.21.0/source/README.md)
- [Moonwave](https://eryn.io/moonwave/)
- [llms.txt adoption](https://www.rankability.com/blog/llms-txt-adoption/)

## Technical design

```
LuaLS (luna's export script: src/luals/doc.lua)  ->  the model (JSON, versioned)
the model  ->  luna.cmd.doc.{terminal, site, markdown, json}   (luna, Lua 5.1)
             site: @std.template pages, luna's Lua tokenizer, the search index
           ->  luna.cmd.doc.doctest  (examples -> programs, run as luna test runs files)
           ->  lints: L80xx, from the model (luna doc / luna lint) and luna's plugin (editor)
```

- **The engine runs inside LuaLS.** LuaLS's `--doc` loads the workspace
  with luna's settings. Its export step is replaced by luna's own
  script, given through `Lua.docScriptPath`, LuaLS's own hook, so none
  of LuaLS's files are edited. The script walks each module file's
  returned value with LuaLS's `vm`: fields, inferred types, classes,
  docs, positions. It writes **luna's model**, a JSON document with its
  own version (`"model": 1`), which `--format json` gives as it is.
- **Rendering is luna's.**
  - Markdown goes through @std.markdown (md4c), with luna's own HTML
    renderer, which resolves intra-doc links and highlights Lua.
  - Pages are @std.template views, embedded in luna.
  - CSS and JavaScript are files of `src/cmd/doc/site/`, embedded with
    `@std.embed`.
  - The highlighter is one tokenizer shared by the site and the
    terminal (`luna.cmd.lib.highlight`).
- **Cache.** The model is cached by the content of the files it reads,
  as `luna lint` caches. `--serve` keeps it in memory and asks LuaLS
  again only for the files that changed.
- **@std's reference** is the same pipeline on luna's own `src/std` (or
  the installed library), with `@meta` stubs read as their modules.
- **Reproducible.** The same sources give the same bytes: no dates, no
  absolute paths, names sorted.

## Project structure

```
src/cmd/doc/doc.lua        the command
src/cmd/doc/model.lua      runs LuaLS, reads and checks the model, names and links
src/cmd/doc/terminal.lua   luna doc <name>
src/cmd/doc/site.lua       pages, assets, search index; site/ (css, js, .lt views)
src/cmd/doc/markdown.lua   --format md
src/cmd/doc/doctest.lua    examples as programs; used by luna test
src/cmd/doc/serve.lua      --serve
src/luals/doc.lua          the export script run inside LuaLS
tests/doc/                 the suite `doc`: fixtures (a project, templates, guides), the site's pages
```

## Testing strategy

- **Model.** Fixtures cover:
  - a module of each shape: a table, a class, a function, a metatable
    `__call`;
  - every annotation of the table above;
  - privacy, inheritance and generics;
  - overloads and operators;
  - `@meta` stubs, templates, an entry point.

  The model's JSON is compared with an expected file per fixture.
- **Terminal.** `luna doc <name>` for each kind of name, an unknown name
  with its suggestion, output on a pipe and widths.
- **Site.** Pages of a fixture project are compared with expected HTML,
  normalized. Links are checked: every `href` resolves. A test checks
  that the site works from `file://` (no absolute URLs) and that two
  builds are byte-identical.
- **Search.** luna runs no JavaScript, so the search is checked in two
  parts:
  - in Lua, the index's data (entries, kinds, signatures, ranking keys)
    and the ranking rules, which are written once as data the script
    reads;
  - by hand, the script itself in a browser, as part of the plan.
- **Doctests.**
  - Passing, failing, `-->` with tables and errors, `no-run`,
    `should-raise`.
  - The implicit module local.
  - `luna test` reports them with the source line.
  - @std's own examples all pass, which checks @std's documentation as
    a side effect.
- **Lints.** A fixture per code in `tests/lint/codes/`, as for every
  lint.
- **Serve.** A change of a module is visible on the next request, and
  the reload event arrives, both under deadlines (tests/watch's style).
- Run with an empty environment, as every suite.

## Boundaries

- **Always:**
  - one model, every output from it;
  - LuaLS's files untouched;
  - pages that work without JavaScript and without the network;
  - every message through `t()`.
- **Ask first:**
  - adding a JavaScript or CSS dependency (there is none);
  - changing @std's docs to fit the renderer instead of fixing the
    renderer;
  - a new annotation beyond `@since`.
- **Never:**
  - fetch anything at build or view time;
  - write outside the output directory;
  - document what the module does not export, unless `--private`.

## Success criteria

1. The reference of every @std module (60 of them, in `luna --tour`'s
   site, with luna's guides) has no `broken-doc-link`, is built in under
   30 s, and every example of @std passes as a doctest.
2. On a project from `luna init`, `luna doc`'s site shows its modules,
   its README as the home page, and search finds `hello` by name and by
   `string -> string`.
3. `luna doc @std.fs.read` prints the signature, docs, errors and example of
   `@std.fs`'s `read` in under 1 s, once the cache is warm.
4. A doctest that fails makes `luna test` fail with the file and line of
   the comment.
5. The site of a project is the same bytes from any path or machine.

## Open questions

1. Where @std's names point from a project's site by default. luna's
   published reference does not exist yet. Until it does, `std_url` is
   empty: @std's names are plain code with a title (decision 46: no site of
   @std is looked for beside a project's). They are checked against the
   inventory luna carries. To confirm.
2. Whether the editor (luna lsp) shows `doctest-failed`. Running every
   example while typing is costly. Proposed: only on save, and only for
   the file saved.

## What the spike found (D1, 2026-10-31)

- **The hook works.**
  - LuaLS's `--doc` with luna's settings and `Lua.docScriptPath`
    pointing at luna's script loads the workspace, with luna's plugin
    and @std.
  - The script replaces `gatherGlobals`, `makeDocs` and
    `serializeAndExport`.
  - LuaLS joins the path to the documented directory's absolute path
    as a string: a script elsewhere is written `/` +
    `../` × (the directory's depth) + its absolute path.
- **A module's value** is the expression of the main chunk's `return`
  (`ast.returns[1][1]`). `vm.getFields` gives its fields, with their
  inferred types (`vm.getInfer(…):view()`), docs, positions, visibility
  and deprecation, and functions' labels, arguments and returns.
- **Shapes found on fixtures**, each to be handled by the model (D2):
  - a table module;
  - a class (its fields include the parent's, and they are to be told
    apart by where they are declared);
  - a function module (`return function …`: its label is the module's
    call);
  - `setmetatable(M, {__call = …})` (the call's arguments are to be
    read);
  - a field set to a local function (`M.twice = helper`: its value is
    to be followed to the function);
  - metamethods that are fields (`__index`: to be listed as
    metamethods, not members).
- **Docs.** `core.hover.description` renders the parameters' docs into
  the text; the model is to take the raw comment and the parameters'
  docs apart (the `@param` and `@return` nodes bound to the function).
- **Unknown tags** (`@since`, `@keyword`) pass LuaLS quietly: no
  warning at any level (open question 3, closed).
- **Doc lints exist in LuaLS:** `incomplete-signature-doc`,
  `missing-local-export-doc` and `missing-global-doc` (pedantic, L6009…)
  already report missing `@param`/`@return`. The `doc` group takes
  them over under its names and levels instead of duplicating them.
- **Time:** luna's whole `src/std` (113 files, 1186 items, 779 with
  docs) takes 10 s on three cores, under the 30 s of success
  criterion 1. A project of four files takes 3 s, mostly loading @std.
- **Found on the way**, fixed apart: a relative `LUNA_CACHE_DIR` made
  LuaLS, started in another directory, lose its built-in definitions
  (false `undefined-global` for `setmetatable`).

## Decisions

1. Outputs: terminal, site, Markdown and JSON, from one model (the user,
   2026-10-31).
2. Examples are doctests, run by `luna test` (the user).
3. A module is what `require` returns (the user).
4. @std is linked, and has a reference of its own, `luna doc @std` (the
   user); luna's whole documentation is `luna --tour` (decision 46).
5. The design is the prototype's, refined (the user).
6. The site has guides, source links, the index, and quality warnings
   as lints of a `doc` group (the user).
7. The search covers names and text, with no server (the user), plus
   signatures (rustdoc's type search: the user asked for Rust's
   quality).
8. `--serve` with a live reload (the user).
9. `luna doc` builds the site, and `luna doc <name>` answers in the
   terminal (the user).
10. The site goes to `dist/doc/` (the user).
11. The interface's language is `[doc] language`, English by default
    (the user).
12. Templates are documented as views (the user).
13. Doctests: each block is a program, and `-->` is checked (the user).
14. Annotations: `@deprecated`, `@see`, `@async`, `@nodiscard` and
    luna's `@since`, and every other annotation a reader needs:
    generics, overloads, operators, enums, inheritance, visibility,
    `@version`. The user asked for Rust's quality.
15. Customization: `title`, `logo`, `favicon`, `accent` and `css` (the
    user).
16. The engine is a script of luna's inside LuaLS, through its
    `docScriptPath` hook, not LuaLS's own export. LuaLS's export is per
    class and global, and luna's unit is the module.
17. What other tools do best is taken where it fits Lua and luna (the
    user asked for outside inspiration, 2026-10-31): see Inspiration.
18. `luna doc --annotate` writes the annotations LuaLS can infer, as the
    fixes of the doc lints (the user, 2026-10-31: affordable because it
    reuses the model and the fixes that luna lint and luna lsp already
    apply). Types only, never prose.
19. Fonts: IBM Plex Sans and JetBrains Mono, carried in the site (the
    user asked for a nicer typeface than the system's, 2026-10-31).
20. The search index splits the words, not the entries (D7,
    2026-10-31). Substrings, abbreviations and signatures compare a
    query with every entry, so `search/index.js` holds them all
    (name, kind, link, summary, types, aliases: about 480 KB for @std,
    loaded when the box is first used). The words of the docs and the
    guides go in it for a small site and, past 64 KiB, in
    `search/words-<hex of the letter's code point>.js`, loaded when a query has a word of that
    letter (decision 49). The ranking is `site.search_rules`, written into the index
    and read by the script and by the tests.
21. A file's doctests are one program with the file's lines (D8,
    2026-11-02): each block's code stays on its own lines and its test
    opens and closes on its fences, so errors carry the comment's
    `file:line` without any mapping. The program is an @std.test file
    run by `luna test`'s child under the file's chunkname (`--doc`).
    Blocks share the file's globals, never their locals. A block's
    implicit local is the module's last name segment (`fs`, `greet`).
22. `luna test` runs the doctests in project mode only: not for the
    paths it is given, not with `--bench` or `--watch`. A quick look
    for ```` ```lua ```` and `@example` comes first, so a project
    without examples never starts LuaLS. With them, the model costs
    about 3 s cold and 0.1 s warm. Without a cache directory (no
    `HOME`), LuaLS works in a temporary directory, so `luna test`
    still runs. `luna doc --check` and `--fix` are `luna test
    --doc-only` (hidden), the second with `LUNA_DOC_FIX` set.
23. After `-->`, a text that reads a name (`x`, `table: 0x…` does not
    parse) is not a literal and is not checked; `math.huge` and
    `math.pi` are allowed. `--fix` rewrites only the checked values
    that differ, as `serialize.dump` writes them, and leaves a
    `--> error:` or a `-->` whose code raises as it is.
24. The doc lints live where their facts are (D9, 2026-11-02). The ones
    a file's code and comments answer are luna's LuaLS diagnostics
    (L8050+: missing-doc, missing-param-type, missing-return-doc,
    bare-url, unknown-doc-section, missing-example), so `luna lint`, its
    `--fix` and the editor have them; their fixes need LuaLS's
    inference anyway. The ones that need every module and @std
    (broken-doc-link, private-doc-link, topics-unknown-item) come from
    the model (`luna.cmd.doc.lints`, L80xx with `model = true`). They
    run in `luna doc`, its `--check` and `luna lint` (after a quick look
    for links), not in the editor. That answers open question 2:
    doctest-failed never runs in the editor. @std's names are checked
    against its stubs' text, not its whole model.
25. A fix may add lines above a line (`fix_insert`, `fix_line`,
    `fix_order`; the plugin's `data.insert`), applied when that line is
    still the one the lint saw: luna lint --fix, `--annotate` and the
    editor's quick fix. `luna doc --annotate [path]` takes one path, the
    command's argument. LuaLS infers few parameter types without
    annotations (a default `x = x or 1` stays `any`), so most fixes are
    returns; the rest keep warning, as the spec says.
26. `doctest-failed` at `allow` turns the doctests off (`luna test` and
    `--check` run none); at `warn` they run and `--check` does not fail
    on them.
27. D10 (2026-11-02):
    - **Topics** leave the module's prose; a type of the module may be
      named there (it stays in Types).
    - **Re-exports** are found by luna's LuaLS script: a field whose value
      LuaLS defines in another file.
    - **Found in the code** is a look at the text, not LuaLS's
      references. It covers the files under `[doc] examples` that
      require the item's module, and a call is the module's local and
      the name (`greet.hello(`) or a method's name (`:greeting(`).
    - **[doc] links** stay URLs: a `file://` URL's inventory
      (`_luna/links.js`) is read, and any other URL takes its names to
      the site's root, unchecked. @std's "inventory" is its stubs
      (`lints.std_has`) and its model.
    - **`--coverage`** counts a module, its functions, values, types,
      methods and own fields as items; examples count over functions
      and methods.
28. `--serve` (D11, 2026-11-02) rebuilds the whole site in memory on a
    change (the model is cached by content) and tells the pages which
    of them changed; only those reload, at their scroll. It watches
    `Luna.toml`, the README, the entry's directory, the guides and
    `[doc] examples`. A module that does not compile is a build error,
    with its E01 code, though LuaLS would document what it reads of
    it. Ports: `--port` (4242) and the 20 after it, then E0713.
29. D12 (2026-11-02), what making every example of @std pass taught:
    - **Work directory.** Each file's doctests run in an empty
      temporary directory, so an example that writes `out.txt` never
      writes into the project; a file an example reads is made by its
      hidden lines.
    - **Implicit local.** A block gets its module as a local unless it
      requires that module or makes a local of its name (the earlier
      rule, "requires nothing", left `tls` undefined in a block that
      required @std.crypto).
    - **`print(x) --> text`** compares what print writes (spaces and
      tabs alike; a quoted string or a number as its value).
    - **int64** values compare with the digits after the arrow.
    - **An ellipsis (…)** marks a value shown in part or one that
      changes from run to run: `--> "3f8e…"`, `--> 1790000000.12 (… now)`.
    - **@std.** A snippet that needs a context gets `# ` lines that make
      it (a database, a reader, a key). One that needs the network, a
      terminal, a host program, files of a project or a running server
      is `no-run`, and so is one that declares tests. `luna doc @std
      --check` runs them all (416, about 8 s) and the doc suite checks
      it.
30. No `--open` (the user, 2026-11-02): opening a browser means running
    a host program (`xdg-open`), which luna does nowhere else. `luna doc`
    prints where the site is, and `--serve` its URL.
31. ```` ```lua no-run ```` blocks are checked by LuaLS, never run
    (done 2026-11-02, after the adversarial review had found it
    missing): `luna doc --check` (and `@std --check`) gives each block,
    with its hidden lines and its implicit local, to luna lint's engine
    as a file of its own (`luna.cmd.doc.norun`), and each diagnostic
    comes back at the comment's line and column. Style, pedantic and
    doc lints are allowed (a fragment need not be tidy); the rest keep
    their levels, so a block that does not parse or uses a name nothing
    defines fails, as rustdoc's `no_run` does not compile. A context
    the example assumes is declared on hidden lines
    (`# local conn ---@type std.net.conn`); a fragment that is not Lua
    (a table field, a method chain) is `ignore`. In @std this found 20
    fragments, 89 undeclared names and two wrong annotations
    (`process.spawn`'s `"pipe"`, `http.status`'s names). Fixed after that review: links
    whose scheme hides behind control characters, the output
    directory's cleanup through a link, pages named like the site's,
    `@example` test files, `--fix` in one run, `--serve`'s port line
    and first failed build, and the generator's keyword locals,
    shebangs, newlines in names and `-->` inside long strings.
32. After a cross-model review (2026-11-02), fixed: `luna doc` exits 1
    on a denied lint or a module that does not compile (the site is
    still written); `--serve` answers only `localhost` (DNS rebinding)
    and keeps each rebuild's news; summaries stop at a code block, a
    list or a heading; a module's comment goes past `---@diagnostic`,
    `---@meta` and `---@module`; `# ` lines inside a long string are
    text; a comment above a line that does not define a name is not its
    docs (nested tables, one-line methods); a class declared twice is
    one type; re-exports are names; `---@example` files and
    `---@overload`s show on the site; every heading id of an item is
    prefixed with its path; guides never share a page. Then (the same
    day) what it had left: an alias's values (`---| v # doc`) and an
    enum's (its table's fields, as written, with the comment above
    each) are listed; a class's `---@operator`s too; `---@version` and
    `---@generic` are badges; the Markdown and the terminal show
    overloads and `---@example` files as the site does; a nested
    table's items are the module's (`m.sub.run`, three levels down),
    and items sort by path; an enum named as its field is found before
    it; luna's L805x lints see modules that return a table literal or
    `setmetatable(M, …)` and the fields of a local's table literal.
    Nested tables made @std's `net.tcp`, `net.unix` and `net.udp`
    examples doctests: they are `no-run` (they open sockets).
33. In luna's own tree (a `src/std` with `std.c` next to the binary),
    @std is documented from its sources, not the copy installed as
    LuaLS's library (2026-11-02): editing @std's docs needs no rebuild,
    and `luna doc` run inside `src/std` is `luna doc @std` (in the terminal;
    decision 46 removed its site), with `--check`, `--coverage` and the
    rest. An installed luna keeps the library.
34. Writing @std's docs (2026-11-03) needed five changes. First, a
    `---@field`'s docs are its line's text followed by the `---` prose
    right above it (after the class's previous annotations). That prose
    is shown, counted and run like a function's docs, so a native
    object's method, declared only as a field, gets examples. Its type
    keeps none of that prose. Second, a guide's link to another Markdown
    file of the guides (`next.md`, `../a/b.md#part`) is that guide's page
    in the site and in the `.md` copies, so links work on GitHub and on
    the site. Third, `-- @std.fs: …` is prose: a tag is `@word` followed
    by a space or the end. Fourth, a fence closes only with one at least
    as long (CommonMark), so a ```` block can show ``` lines. Fifth,
    `missing-doc` reads the prose above a table's `---@class` (LuaLS
    gives it to the class), and @std's internal parts export nothing to
    the doc lints.
35. A private table's members are private (2026-11-03). An item is
    private when any part of its path is: a name that starts with `_`,
    or a parent marked `---@private`/`---@package`. `net._internal.x`
    is no public item: not on the site, not in `--coverage`, not wanted
    by the doc lints (`lint.exports` never reaches into a table's
    fields).
36. `--coverage` counts the metamethods a user relies on (2026-11-03):
    `__eq`, `__lt`, `__le`, `__tostring`, `__call`, `__len`, `__concat`,
    `__unm`, `__pairs` and the arithmetic and bitwise ones, as items
    (documented or not) and as functions (with or without an example).
    The implementation ones (`__index`, `__newindex`, `__gc`, `__mode`,
    `__metatable`) never count, whether or not they have docs; the site
    still lists every metamethod. `missing-doc` (L8050) and the other
    export lints want exactly that same set, so a metamethod that
    coverage counts is one the lint asks for (the list is
    `model.USED_METAMETHODS`, copied in `lint.exports` because it runs
    inside LuaLS). It is not a model lint: it was never one.
37. Options are documented as named classes (2026-11-03): an options
    table is a `---@class <module>.<function>_options` with a `---@field`
    per option and its default (internals/writing.md), never an inline
    `{a?: T}` type. A field of a type named `…options` that is a function
    taking no `self` is a callback the caller passes: `--coverage` counts
    it as documented, not as a function that needs an example. A function
    field of any other type (an encoder's `encode`) is a function.
38. A project sets its site's colours in Luna.toml (2026-11-03), not in
    CSS: `[doc.theme]` (the light theme) and `[doc.theme.dark]` take a
    colour (`#rgb`, `#rrggbb`, `#rrggbbaa`) per plain name: background,
    text, muted, border, accent, accent_hover, link, link_hover, sidebar, sidebar_hover,
    card, code, inline_code, scrollbar, and the syntax's keyword, string,
    comment, number, function, type, operator, annotation
    (`luna.cmd.doc.theme`). Each becomes the site's CSS variables, applied
    as luna's own themes are (the switch, else the system), written
    before `css` so a stylesheet still wins. Unknown names are E0602,
    anything but a colour E0603; a value never reaches the page unless it
    is a hex colour.
39. Translated guides are Markdown files next to the original
    (2026-11-03), with nothing to configure. `<name>.<lang>.md` is the
    translation of `<name>.md` when `<lang>` is one of luna's interface
    languages (`en es pt fr it ro ca`, the list of `[doc] language`):
    `docs/start/hello.es.md`, and the home `docs/index.es.md` (with a
    README as the home, `README.es.md` beside it). Any other `x.y.md`
    (`v1.2.md`) is an ordinary guide. A translation whose original is
    missing, or that is in the site's own language (`[doc] language`:
    the originals are written in it), is error E0714 naming the file;
    `luna doc`, `--check`, `--serve` and `luna test` refuse it
    (`luna.cmd.doc.guides`).
    - The site is built once per language present: the default language
      at the root, each other under `<lang>/` (`es/index.html`,
      `es/guide.start.hello.html`, `es/std.fs.html`). Every page exists in
      every language, with the same name, so the language switcher (a
      `<details>` menu in the top bar, only when there is more than one
      language; plain relative links, no storage) goes to the same page.
      The shared assets (`_luna/site.css`, `site.js`, the fonts, the
      project's logo, favicon and CSS) are written once, at the root;
      each language has its own search index (`<lang>/_luna/search/`),
      inventory, A-Z, `llms.txt`, `llms-full.txt`, `.md` copies and
      source pages. `site.js` reads the language from `data-lang` on its
      script tag.
    - In a language, the interface is that language's (luna's catalogs),
      a guide is its translation when there is one and the original
      otherwise (with a note, "This page is not translated yet", and
      `lang` of the original on its text), and the reference pages are
      the same content: docs comments are not translated. Titles and
      `order` come from each file's own front matter; a guide's page name
      is always the original's, so page names and the `-2` that
      separates two guides sharing one never depend on the language.
    - `.md` links between guides resolve inside the same language
      (`next.md`, also `next.es.md`). A relative `[doc] std_url` gets the
      way up from `<lang>/`.
    - Doctests: a translation is a guide with its own file, so
      `luna test`, `luna doc --check` (no-run blocks through LuaLS too)
      and `--doc-std` run its blocks as `doc: docs/x.es.md (block N)`; its
      code may differ from the original's. `luna doc <name>` and
      `--format md|json` are unchanged.
40. What `luna doc` accepts (2026-11-04):
    - **@std's names are written `@std.fs.read`** in every example,
      help text and doc; `fs.read` and `std.fs.read` keep working in a
      project as a convenience. Only a project's own names are bare
      (`luna doc greet.hello`). The code's examples (E0711) follow.
    - (Superseded by decision 46: `@luna` and @std's sites are gone.)
      **`@luna` is luna's whole documentation**: its guides (docs/, in
      luna's tree) and @std's reference, the site `luna doc @std` used
      to build. **`luna doc @std` is @std's reference alone**: its home
      lists the modules, with no guides. Both take `--serve`, `-o`
      (the site goes to `<dir>/std` and `<dir>/luna`), `--check`,
      `--coverage` and `--format`; a name is looked up the same way in
      both (`luna doc @luna <name>` does not exist: `@std.fs.read`).
      An installed luna has no docs/: `@luna` is then `@std`'s pages
      under luna's title. `luna doc` inside luna's `src/std` stays
      @std's reference. `luna doc @std --check` checks @std's blocks
      through LuaLS and runs `luna test --doc-std`, which keeps running
      both @std's examples and docs/'s; `@luna --check` also checks the
      guides (translations, no-run blocks).
    - A project's site finds @std's or @luna's reference built beside it
      (`<out>/std`, else `<out>/luna`) for its `std_url`.
41. Files as arguments (2026-11-04): `luna doc ./hello.lua`,
    `luna doc a.lua b.lua`, in a project or not.
    - An argument is a file when it is an existing **file**, or ends in
      `.lua` (an existing directory is a name, so `luna doc http` still
      asks for the module). A `.lua` that does not exist, or is not a
      file, is E0716 and names it. Files and a name, or two names, are
      E0717. `@`-names are never files. `--annotate` takes paths (files
      and directories) as before.
    - The model is the whole project's (the files' project is the first
      file's nearest `Luna.toml`, and every file must be under it), or the
      directory the files share when they are in none (`/` is refused:
      LuaLS reads every Lua file under its workspace), then restricted
      to the modules and types those files define (`model.build`'s
      `files`, `model.restrict`). A file's module is named as `require`
      finds it, else by its path (`tests.greet`); `[doc] exclude` does
      not hide a file that was asked for. Links to other modules still
      resolve for the lints; a site of the files has no page for the
      rest, so those names are plain text.
    - In the terminal: each module, then each of its items in full, each
      type and its methods (`terminal.show_files`); a file that defines
      no module is E0711. LuaLS reads only `.lua` files: an existing file
      named otherwise gets that same error.
    - `-o dir` or `--serve` make a site of only those files (no home
      README, no guides; sources, search and the reference of @std as
      for any site); `--format`, `--coverage` and `--annotate` work on
      them; `--check` runs the doc lints, the no-run blocks and the
      examples of those files (`luna test --doc-files <files>`, hidden,
      like `--doc-only`), and `--fix` rewrites their `-->`.
42. A name needs a project (2026-11-04). `luna doc <name>`, `luna doc`,
    `--serve`, `--format`, `--coverage` and `--annotate` without paths
    outside a project (no `Luna.toml` here or above) fail at once, before
    LuaLS starts, with E0715 (`--check` and `--fix` keep E0712). What
    works anywhere is luna's own or names its files: files (decision
    41), `@std` and `@std.<name>` in the terminal; inside
    luna's `src/std` every name is @std's. The check runs before
    anything else is loaded: outside a project `luna doc greet.hello`
    answers in about a tenth of a second.
43. Error codes of 2026-11-04: E0715 `doc-name-needs-project`, E0716
    `doc-missing-file`, E0717 `doc-bad-arguments`.
44. A name builds only the models it needs (2026-11-04). Cause:
    `luna doc <name>` built the project's model and @std's every time,
    before looking at the name, so a name that did not exist (E0711)
    cost the same as one that did, and both cost both. Measured in a
    `luna init` project, `env -i`, three cores: a name, known or not,
    took 1.2 s warm (the project's model 0.04 s, @std's 1.15 s: 0.24 s
    reading its cached LuaLS report, 0.9 s in `model.from_raw`) and 20 s
    cold (LuaLS on the project, 4.7 s, then on @std's 60 modules, 15 s).
    The suggestion never ran LuaLS again: it read the models already
    built. Fix (`terminal.sources`, `terminal.show`):
    - `terminal.show` takes loaders, called in order, each once and only
      if the earlier ones lack the name; the suggestion (`model.suggest`)
      reads the models they returned and builds none.
    - `@std.x` and `std.x` are looked up in @std's model alone (and in
      luna's `src/std`, every name); a project's name (`greet.hello`,
      `User:greeting`, `nothing`) in the project's alone; a bare name
      whose first part is a module of @std (`fs.read`, from
      `model.std_modules`, a directory listing) in the project's, then
      @std's, as before. A name that is nothing's now suggests from the
      project's names only.
    - The cache is as it was (by content, in `luals.doc`).
    - After: a project's name, known or not, 0.09 s warm and 4.9 s cold
      (LuaLS's cold start on the project, inherent); `@std.x`, known or
      not, 1.2 s warm (the model of @std is built, 0.9 s of it in
      `model.from_raw`; caching the built model is the next step) and
      15 s cold; `fs.read` and `fs.nope`, the project's and @std's. An
      unknown name costs what a known one of its kind does.
    - tests/doc/terminal_test.lua counts the models built through
      `luals.doc`: one for a project's name or an `@std` name, known or
      not, two for `fs.read`; E0711 and its suggestion are unchanged.
45. The built model is cached too (2026-11-04). Cause: with LuaLS's
    report cached (decision 44), a warm `luna doc @std.fs.read` still
    took 1.2 s: 0.24 s reading the report and 0.9 s in `model.from_raw`.
    Fix (`model.cached`, `luals.doc_key`, `luals.model_file`):
    - `model.build` and `model.std` ask `model.cached(dir, luals_opts,
      from_opts, tag)`. Its key is the sha256 of `luals.doc_key` (the
      report's own key: luna's executable size+mtime, which versions the
      model code as the runtime cache does, LuaLS, the settings and
      the content of every file read; computed without running or
      decoding anything), `model.VERSION`, the root, `dirs`, `entry`,
      `exclude`, and a tag (`project` with the files asked for,
      `std-source` or `std-library`). The file is
      `<cache>/luals/model-<key>.lua`, written to a temporary and
      renamed, pruned with the reports.
    - Data only, as Lua source loaded with `loadstring` under
      `setfenv(chunk, {})` (bytecode refused): measured on @std's 2.2 MB
      model, `@std.serialize` took 1.5 s to write and 1.2 s to read,
      this 0.07 s to read (JSON 0.09 s, but it loses the empty-array
      marks and `false`/`nil` distinctions the model relies on). The
      dumper refuses what is not a tree of data (a shared table, a
      function, a metatable other than JSON's array mark, written
      `A{…}`) and then nothing is stored. `names` is not stored (its
      entries are shared between aliases): `model.index` makes it
      again on a hit.
    - A missing, corrupt, foreign or stale file (wrong version or
      root, not a model, code that errors) is a miss: the model is
      built and the file rewritten, without a message.
    - The cold path is unchanged (the dump costs about 0.1 s on top of
      15 s); a project's model, the same function, 0.09 s warm as
      before (it was already cheap).
    - Measured (`env -i`, three cores): `@std.fs.read` warm 1.2 s ->
      0.2-0.27 s; `@std.nope` warm 1.2 s -> 0.33 s; cold 15 s as
      before; a project's name warm 0.09 s; `luna doc @std -o dir` warm
      10.5 s -> the same (rendering the site dominates, not the model).
    - tests/doc/model_cache_test.lua: a warm lookup does not call
      `model.from_raw` (a counting seam), a changed source or option
      misses, damaged files are ignored and rewritten, and the cache
      file's code cannot reach globals.
46. `luna doc @std` is the terminal's; `luna --tour` is the site (the
    user, 2026-11-07). Cause: two ways to read luna's documentation as a
    site (`@std` and `@luna`, each with `-o` and `--serve`) rebuilt the
    same thing on every run (10 s warm, 15-20 s cold), wrote into the
    user's directories, and made the reference of @std depend on where it
    was built. Now:
    - **`luna doc @std` never writes to disk.** It prints @std's modules
      with their summaries (`terminal.show_index`, `md.overview`);
      `@std.fs.read` and the other names are as before. `-o dir` and
      `--serve` with `@std` are E0718 (`doc-std-terminal-only`), which
      points to `luna --tour`, before anything is built. `--format md|json`
      with `@std` goes to the standard output (`-o -`); `--check`,
      `--fix` and `--coverage` stay (developer tools, no site). Inside
      luna's `src/std`, `luna doc` alone is `luna doc @std`.
    - **`@luna` is removed**: it is an ordinary name now (E0715 outside a
      project, E0711 inside). What `@luna --check` checked (the
      translations of docs/'s guides, E0714, and their no-run blocks) is
      checked by `luna doc @std --check` when luna's tree has a `docs/`.
    - **`luna --tour`** (`luna.cmd.tour`, a flag of the app like
      `--explain`; no `--port`, to keep the help one line) serves
      `<prefix>/lib/luna/docs/` as it is with `serve.static`: localhost
      only (the Host check of `--serve`, shared), port 4242 and up to 20
      more, no rebuild, no watcher, no reload script, Ctrl-C stops it.
      A path with `..`, a backslash, a NUL or a link out of the directory
      finds nothing. A missing directory is E0719 (`tour-not-installed`):
      run xmake.
    - **xmake builds the directory** (target `tour`, after `luals`;
      scripts/xmake/tour.lua): the fresh luna runs `scripts/tour.lua`,
      which calls `luna.cmd.tour.build` (the model of @std from `src/std`,
      docs/'s guides, title "luna", the site assets of `lib/luna/doc`).
      It writes `lib/luna/docs.tmp-<pid>` and renames it over the old
      one, so a failed build leaves no half of a site. A stamp,
      `build/tour.stamp`, holds the sha256 of the inputs (src/std/**.lua,
      docs/**, src/cmd/doc/**, src/cmd/tour/**, src/luals/doc.lua,
      the fonts, the two scripts): with the stamp and the site in place
      nothing runs. lib/ is not in the binary, so `xmake bootstrap`'s
      fixed point is untouched.
    - **A project's site no longer looks for @std beside it.** `[doc]
      std_url` is the only way to link @std's names; without it they are
      plain code (the site's resolver finds nothing and the inventory
      still checks them).

47. The tour's site is shared across languages and stored compressed
    (the user, 2026-11-09). Cause: with the guides in six more languages
    `lib/luna/docs` grew from 29 MB to 208 MB in 7050 files, 12 MB of it
    per language being the highlighted sources, identical in every one.
    Only the tour build (`luna.cmd.tour.build`) uses what follows; a
    project's `luna doc` site is unchanged.
    - **`site.build` option `share`.** For a language other than the
      default: no `source/` pages (their links are `../source/...`, the
      root's), no `_luna/links.js` (nobody reads a translation's), and the
      Markdown of the reference (modules and types, identical in every
      language) only at the root (`copy as Markdown` and the language's
      `llms.txt` point to `../std.x.md`). The root's source pages lose
      their language switcher (a translation has none to go to); they stay
      in English. Reference pages, guides, `all.html`, `search.html`, the
      search index and `llms-full.txt` stay per language: their labels
      and texts are translated. Every link is still relative.
    - **`write` option `compress`** (`format` "br" or "gz", `level`,
      `keep(path)`): every text file (html, md, txt, js, css, json, svg,
      xml) is stored as `<path>.br` (or `.gz`) with no uncompressed copy,
      unless that is not smaller. Deterministic: brotli has no header
      data and gzip's has no time and no name, so two builds are the same
      bytes. The manifest names the stored files.
    - **Brotli at level 10.** Measured on the whole shared site (120 MB
      in 4541 files, compressing everything, 3 cores): gzip -9 24.2 MB in
      4 s; brotli 9 22.2 MB in 26 s; brotli 10 20.4 MB in 63 s; brotli 11
      about 5 % smaller than 10 but 190 s, which doubles the build (the
      tour step goes from 2.5 to 5 minutes). Brotli beats gzip by 16 % at
      level 10 for one more minute; level 11 is `opts.level` of the
      build, not the default.
    - **The root's English Markdown and `llms*.txt` stay as they are**
      (about 3 MB): `luna --llms` points agents at `llms.txt`,
      `llms-full.txt` and the `.md` files they link, which an agent reads
      with `cat` and `grep` and could not read compressed.
    - **`serve.static` serves what is stored.** For `<path>` it looks for
      the file, then `<path>.br`, then `<path>.gz`; a stored file is sent
      as it is with `Content-Encoding` when the request's
      `Accept-Encoding` takes that coding (`q=0` refuses it) and always
      with `Vary: Accept-Encoding`; otherwise it is decompressed on the
      fly with @std.compress and sent plain. The Content-Type is the name's
      without the suffix. The refusals (Host, `..`, NUL, backslash, links
      out of the directory, 404) are those of plain files. Nothing is read
      at start: `luna --tour` starts as fast as before.
    - **A plain mode** for a static host (GitHub Pages, `file://`):
      `luna run scripts/tour.lua <dir> --plain` writes the same site
      (sources shared, links relative) with every file as it is and no
      `.br`/`.gz`. xmake builds the compressed form into `lib/luna/docs`.

48. The headings follow the documentation's language, not luna's (2026-12-05). Cause: with `LUNA_LANG=es`,
    `luna doc @std.toml` printed `## Funciones`, `## Tipos` and `Otros` over a module whose prose and
    sections (`# Examples`, `# Errors`, the topics) are English, a page in two languages. Decision: the
    headings and labels luna adds (`Functions`, `Types`, `Parameters`, `Returns`, `Errors`, `Methods`, `Fields`,
    the kinds, `Extends`, `See also`, the overview's hint) are in the language of what is documented:
    - @std is English: its pages (the terminal, `--format`, Markdown) have English headings whatever
      `LUNA_LANG` says.
    - A project's pages are English unless the project says its docs are in another language with
      `[doc] language` (`en`, `es`, `pt`, `fr`, `it`, `ro`, `ca`). That key already existed (the language of
      the site's interface and of the originals of the guides, decision 38's translations): no second key
      (`lang`) was added, one setting says what language the docs are written in. The model carries it as
      `m.language` and `luna.cmd.doc.markdown.use` sets the translator (`t.at(lang)`) before each page is made;
      the site already took its labels from the same key.
    - luna's own messages (errors, `--help`, progress lines) keep following `LUNA_LANG`.
    - The tour site's translated guides are unaffected (they are built per language with `site.build`).
    Tests: tests/doc/terminal_test.lua (@std is the same under `LUNA_LANG=es` and `en`; a project in Spanish).
49. Pretty URLs and the search parts' names (2026-12-09), both found by the website, which had turned pretty URLs off and
    dropped three files to be served by Netlify.
    - **The head script never loops.** Every page started with a script that added "/" to any path with no extension. On a
      host with pretty URLs `/all.html` is served at `/all`, the script went to `/all/`, the host sent it back to `/all`:
      a reload for ever. Now (`layout.lt`, `directory` of `page()`): only a page that is an `index.html` is given the
      slash (it is a directory's page, its relative links need it); a page with a name of its own never is; and a URL the
      script has left once it does not leave again (the URL it left is kept in `sessionStorage`, or in `window.name`
      without it, and forgotten when a page loads at the URL the script wants), whatever the host does. `file:` stays
      untouched and every link stays relative. Test: tests/doc/build_test.lua (the script of an index page and of named ones).
    - **A part of the search is named in ASCII.** `search/words-<letter>.js` was named by the word's first character, so an
      accented letter made a file name some hosts refuse. The name is the hex of the letter's code point
      (`words-77.js` for `w`, `words-e9.js` for `é`); the index still keys the parts by the letter itself, and the script
      builds the name with `codePointAt(0).toString(16)` (`shard_name` in `site.lua`). Test: tests/doc/search_test.lua
      (words that start with `é` and `€`, every file name ASCII).

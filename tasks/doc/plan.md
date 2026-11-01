# Plan: `luna doc`

Spec: [`docs/specs/luna-doc.md`](../../docs/specs/luna-doc.md). Tasks: [`todo.md`](todo.md).
The design: the mockup canvas (claude.ai artifact "luna doc mockup":
module page, type page, search, terminal, phone).

## Order

The engine first: everything renders from the model, and the model comes
from a script inside LuaLS through a hook nothing of luna uses yet. Then
the outputs from the cheapest to the richest, the doctests and the lints
(which reuse the model), the extras, and @std's reference as the large
test of all of it.

```
D1 spike: docScriptPath ─ D2 model ─┬─ D3 terminal ─ D4 md, json
                                    ├─ D5 HTML core ─ D6 site ─ D7 search
                                    ├─ D8 doctests
                                    └─ D9 doc lints, --annotate
D10 extras (Topics, inheritance, re-exports, found in code, inventories, llms.txt, --coverage)
D11 --serve, --open
D12 luna doc @std (every example of @std a passing doctest)
D13 docs, review, archive
```

### D1. Spike: luna's export script inside LuaLS (fail fast)

- `src/luals/doc.lua` is given to LuaLS's `--doc` through
  `Lua.docScriptPath` (the path is joined to the doc root as LuaLS does:
  check how a path outside it is written). It replaces `gatherGlobals`,
  `makeDocs` and `serializeAndExport`. For each module file it finds
  the returned expression of the main chunk and walks it with `vm`:
  - fields and their inferred types;
  - functions (`args`, `returns`, overloads, generics);
  - classes, docs and positions.
- The fixtures are four modules: a table of functions, a class with
  methods and a parent, a module that is a function, and a metatable
  `__call`.
- Recorded in the spec:
  - the model's first shape;
  - whether `@since`, `@example` and `@keyword` pass LuaLS quietly
    (open question 3);
  - the time for luna's `src/std`.
- If the hook cannot do it, the fallback is to run the same walk as a
  script started like `--doc` (LuaLS's own `lclient`). Decide before D2.

### D2. The model

- `luna.cmd.doc.model` runs LuaLS (`luals.doc(...)`, settings as lint's).
  It reads and checks the JSON (`"model": 1`) and resolves names:
  - the project's modules;
  - @std;
  - methods with `:`;
  - `std.x` and `@std.x`.

  It applies privacy (`_name`, `@private`, `@package`, `--private`) and
  `[doc] exclude`, and resolves intra-doc links. Results are cached by
  content.
- `[doc]` goes into Luna.toml's strict schema (luna.cmd.lib.config).
- Tests: the model of each fixture against an expected JSON file, plus
  unit tests of name resolution and link resolution.

### D3. The terminal

- `luna doc <name>` uses luna --explain's renderer (`luna.cmd.lib.markdown`
  and `highlight`).
  - It covers every kind of name and the "did you mean" of an unknown
    one.
  - Output is plain Markdown on a pipe.
  - It stays under 1 s once the cache is warm.
- The command: `src/cmd/doc/doc.lua`, flags, codes, i18n.

### D4. Markdown and JSON

- `--format md` writes one file per module and type, with links
  between them. `--format json` writes the model, to `-o dir` or `-`.

**Checkpoint A:** the user tries `luna doc <name>` on a project and on
@std.

### D5. The HTML core

- An HTML renderer over @std.markdown (md4c): intra-doc links, headings
  with anchors, and Lua highlighted by the shared tokenizer
  (luna.cmd.lib.highlight gains an HTML output).
- Pages are @std.template views embedded in luna
  (`src/cmd/doc/site/*.lt`). The CSS comes from the mockup, light and
  dark, with tokens for `[doc] accent`.
- The fonts are IBM Plex Sans and JetBrains Mono woff2 subsets, pinned
  in scripts/deps.lock (fontsource's latin and latin-ext files, sha256)
  and embedded with @std.embed.
- Module and type pages, compared with expected HTML (normalized).

### D6. The site

- Pages: home (README or docs/index.md), guides (docs/*.md with front
  matter, nested sections), index A–Z, types, views (templates),
  source pages with line anchors.
- Navigation: sidebar, table of contents, theme switch (remembered),
  phone drawer, print styles.
- `[doc]` keys: title, logo, favicon, accent, css, fonts, source,
  language. The interface strings go through luna's catalogs.
- The site is reproducible: two builds are the same bytes. It works
  from `file://`, and every `href` resolves (checked by a test).

### D7. Search

- The index is written as JavaScript files (`search/*.js`, split by
  first letter for large sites), loaded by `<script>`.
- The search covers names (ranking), text, signatures (polarity
  matching) and `@keyword` aliases. Its ranking rules are data shared
  with a Lua test.
- The script covers keyboard use, `?q=` and highlighting on the target
  page. It is tried by hand in a browser.

**Checkpoint B:** the user browses the site of a project and of @std.

### D8. Doctests

- `luna.cmd.doc.doctest` turns each block into a program:
  - hidden `# ` lines run but are not shown;
  - `-->` values and `--> error: …` messages are checked, with `...`
    allowed;
  - blocks may be `no-run`, `ignore` or `should-raise`;
  - a block that requires nothing gets the implicit module local;
  - `---@example` files run like the other blocks.
- `luna test` runs them (named `doc: …`, with the source line), and
  `luna doc --check` runs them alone.
- `luna doc --fix` rewrites each `-->` with the value the code gives.

### D9. The doc lints and `--annotate`

- Codes L80xx in a new group `doc` (registry, explanations, `luna
  --explain`, fixtures in tests/lint/codes/). They come from the model
  in luna doc and luna lint. In the editor, luna's plugin runs the ones
  that need no run.
- Fixes for missing-param-type and missing-return-doc: the inferred
  annotations, written by `--annotate`, `luna lint --fix` and the quick
  fix.

### D10. Extras

- `# Topics`, inherited docs and "Re-exports".
- "Found in the code" (calls in `examples/` and `tests/`, LuaLS's
  references) and "Mentioned in" (guides).
- `links.js` inventories, `[doc] links`, and @std's inventory in luna.
- `.md` beside each page, `llms.txt` and `llms-full.txt`.
- `--coverage`.

### D11. `--serve`, `--open`

- `--serve`: @std.http on localhost, fs.watch, a rebuild of the pages
  that changed, a reload by SSE that keeps the scroll, and build errors
  shown in the page.
- `--open`: opens the site in the browser (`xdg-open` through
  @std.process; luna runs no other host program, so it only prints the
  path when there is no opener). To confirm with the user at D11.

### D12. `luna doc @std`

- The reference of every @std module (`@meta` stubs read as their
  modules), with no broken link, in under 30 s.
- Every example of @std passes as a doctest. An example that is wrong
  is a bug of its module's docs, fixed in a commit of its own.

**Checkpoint C:** every suite passes, `xmake bootstrap` runs, and the
user reviews.

### D13. Docs, review

- Updates to the spec, AGENTS.md, the README, docs/editors.md (doc
  lints in the editor), tools-map and roadmap.
- The adversarial review in a fresh context, then the cross-model offer.
  The plan is archived.

## Commits

One per task, each a Conventional Commit:
- `feat(cmd): luna doc …`;
- `feat(luals): …` for luna's scripts in LuaLS.

Fixes of @std's docs found by D12 go in commits of their own.

## Risks

| Risk | Mitigation |
|---|---|
| `docScriptPath` cannot reach a module's returned value, or its path rule breaks outside the root | D1 first; the fallback is a script started as LuaLS's `--doc` starts its client |
| LuaLS's `--doc` on @std is slow (it loads every type) | measured in D1; the model is cached by content; `--serve` asks again only for what changed |
| Signature search is noisy (Lua types are loose) | polarity and short-first ranking; checked on @std in D12 |
| @std's examples do not all run (sockets, time, files) | `no-run` where they cannot, decided per example; a real mistake is fixed |
| Fonts: subsetting needs a tool luna does not have | pinned prebuilt subsets (fontsource's latin and latin-ext woff2) |
| `--open` needs a host program (`xdg-open`) | decided with the user at D11; the fallback prints the path |

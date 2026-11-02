# Plan: `luna lsp`

Spec: [`internals/specs/luna-lsp.md`](../../../internals/specs/luna-lsp.md). Tasks: [`todo.md`](todo.md).

## Order

The risky part comes first: a proxy that passes LSP through in both
directions, reading stdin through @std.async. Then each thing luna
changes, one slice at a time, each with its cases in the `lsp` suite.
Templates come last: they need the translator moved first.

```
P1 pass-through ─┬─ P2 workspace ─┬─ P3 diagnostics ─ P4 Luna.toml watch
                 │                └─ P5 documents + formatting ─ P6 codestyle-check
                 │                   P7 code actions (after P3)
                 └─ P8 translator ─ P9 plugin (.lt) ─ P10 proxy for .lt
P11 docs, editors (Helix by hand, a multi-file project), review
```

### P1. Pass-through (spike, fail fast)

- `luna.cmd.native.read(fd, n)`: a single `read(2)` that returns at most
  `n` bytes, `""` at the end of input, and nil plus a message on error.
  It lives in `src/cmd/run/` next to `run_script`, or in a
  `src/cmd/lsp/native.c` of its own registered the same way.
- `src/cmd/lsp/rpc.lua`: Content-Length framing over a buffer. It is
  pure: bytes in, messages out, so it can be unit tested.
- `src/cmd/lsp/lsp.lua`: the command (`--stdio` accepted). It spawns
  LuaLS (`luals` gains `luals.serve(settings)`, which writes the
  settings file and the log and meta directories, then spawns with
  pipes). It runs two tasks, editor→LuaLS and LuaLS→editor, and exits
  after `exit`, at the end of stdin, or when LuaLS dies.
- `tests/lsp/run.sh`, `tests/lsp/lib/client.lua` (deadlines on every
  read) and `tests/lsp/lsp_test.lua`, added to tests/run.sh and
  tests/README.md. The first cases: initialize, hover on `fs.read`,
  `shutdown`/`exit` give 0, stdin closed gives 1, and no LuaLS is left
  over.
- Measured and recorded in the spec: the time luna spends per message
  on a large completion response (success criterion 4). If it is over
  5 ms, the fallback is to pass on messages that luna does not change
  after a cheap look at their method and id.

### P2. Workspace and settings

- `src/cmd/lsp/workspace.lua` takes the root from `initialize`, finds the
  project and builds the settings with lint's rules. To share them with
  `lint.engine`, the code that builds `module_paths`, `ignore`,
  `statuses` and `std_source` moves to one function both call, so the
  two cannot diverge.
- `initialize`'s response loses range and on-type formatting. It still
  offers document formatting.
- Cases: a multi-file project (`src/` with modules required by name, and
  `lib/`) gives definitions across files and no `undefined` for
  required modules; `@std.x` and `std.x` resolve; nothing is written to
  the project.

### P3. Diagnostics

- `src/cmd/lsp/proxy.lua` converts LuaLS's diagnostics into luna's:
  code, `source = "luna"`, severity by level, `allow` dropped, and
  `[lint].exclude` applied. It keeps each uri's last raw list.
  The parts of `engine.run` that do the same conversion are shared, not
  copied.
- Cases: L3001 and one of luna's lints (xx50+); `[lint.levels]` allow and
  deny; parse errors as L1000; didChange makes diagnostics follow the
  text.

### P4. `Luna.toml` watched

- An `fs.watch` task on the root watches `Luna.toml`. On a change it
  reloads the project, rewrites the settings file (LuaLS reloads it
  itself) and republishes from the raw lists. A bad `Luna.toml` is
  reported once with `window/showMessage`, and the last good
  configuration stays.
- Cases: a level changed while running; a broken `Luna.toml` and then a
  fixed one.

**Checkpoint A** (after P4): the `lsp`, `lint` and `fmt` suites pass,
the user tries Helix on a project, and we review together.

### P5. Documents and formatting

- `src/cmd/lsp/documents.lua` keeps each open document's text from full
  and incremental changes, with UTF-16 positions. It has unit tests with
  non-ASCII text.
- `src/cmd/lsp/format.lua` formats a document's text through
  `luna.cmd.fmt.format` (a temporary copy, `files`, then `final`). The
  result is one edit of the whole document, or none. Errors are
  E0901/E0902/E0903 as LSP errors, and `[fmt].exclude` gets no edits.
- Cases: the edit equals `luna fmt -` with sorted requires and `[fmt]`
  applied; a file that does not parse gives E0901.

### P6. codestyle-check live

- When L6007's level is not `allow`, luna formats the open document 0.5 s
  after its last change. A newer change cancels the pending run. The
  result is merged into the published list.
- Cases: enabled, the diagnostic appears, then goes away after
  formatting; disabled, nothing runs.

### P7. Code actions

- In `codeAction` requests, luna's codes in `context.diagnostics` are
  turned back into LuaLS's names. luna's lints that carry a fix
  (`data.fix`, as `luna lint --fix` reads it) are offered as a quick fix.
- Cases: LuaLS's "disable diagnostic" action on L3001 works; a luna
  quick fix applies and gives what `--fix` gives.

**Checkpoint B** (after P7): every suite passes, and we review together.

### P8. The template translator

- `src/std/template/internal/translate.lua` takes `translate` from
  template.lua. It returns pieces `{start, finish, text}` covering the
  source, and the declarations. It is written for Lua 5.1 and 5.5.
- `---@helper name type`: a declared helper missing from `opts.helpers`
  is an error when compiling. Declarations become plain comments in the
  chunk. Inputs, helpers and the template functions are typed locals on
  line 1. The chunk also gets the helpers and template functions as
  arguments (`run`).
- `template_env.lua` becomes the class `std.template.env`, which takes
  the four globals out of the library.
- `template_test.lua`: the concatenated pieces equal `to_lua`'s output in
  every case, the ranges cover the source, plus `---@helper` and the
  missing-helper error. Existing cases keep passing, in `luna run` and
  as binaries. std-template.md is updated (decisions 10–13, a new
  decision for helpers).

### P9. The plugin and `.lt`

- The settings get `files.associations = {"*.lt": "lua"}`. The plugin's
  `OnSetText` runs the installed translator
  (`luna/library/@std/template/internal/translate.lua`) for `.lt` uris
  and returns LuaLS's diffs. When translation fails, it returns only the
  line breaks.
- The translator also runs inside LuaLS through `luals.run_script`
  (Lua 5.5), so the pieces are known to be the same in both Luas.
- Cases: an undefined name inside a tag reported at its own line and
  column; a typed input's misspelled field; hover on a helper.

### P10. The proxy for `.lt`

- luna's own errors for templates (`template-error`, a new code in the
  registry with its explanation) are merged per uri.
- A position request outside a tag's code gets no result without
  reaching LuaLS. Code ranges come from the same translator.
- Edits are kept only where they land in code; there are no semantic
  tokens and no formatting for templates.
- Cases: from the spec's list for `.lt`.

**Checkpoint C** (after P10): every suite passes, `xmake bootstrap` runs
(P1 touches C linked into luna), and we review together.

### P11. Docs, editors, review

- `internals/editors.md` covers Neovim, Helix and VS Code, plus an HTML
  server for `.lt`. The README's tour, AGENTS.md (state, layout,
  gotchas), tools-map and roadmap are updated, `internals/errors.md` is
  regenerated, and the spec moves to **implemented**.
- By hand in Helix: a multi-file playground project (modules in `src/`
  and `lib/`, `@std`, a template with a layout and helpers), checking
  definitions across files, live diagnostics, formatting on save, and a
  `Luna.toml` change while open.
- The adversarial review in a fresh context (the artifact and the spec
  only), then the offer of a cross-model review. The plan moves to
  `tasks/archive/lsp/`.

## Commits

One per task, each a Conventional Commit:
- `feat(cmd): luna lsp …` for P1–P7 and P10;
- `feat(std): …` for P8;
- `feat(luals): …` for P9;
- `docs: …` for P11.

Fixes go in commits of their own.

## Risks

| Risk | Mitigation |
|---|---|
| stdin through async: stdio's buffer hides data from `readable(0)` | P1 reads with `read(2)` and keeps its own buffer; first task, so a failure is known on day one |
| Decoding every message costs too much on large responses | measured in P1; fallback: pass on unchanged messages after a cheap look at their method and id |
| LuaLS's reload of `--configpath` on a change misses a key (e.g. `runtime.path`) | P4's case checks a level and a path change; otherwise restart LuaLS behind luna and replay the open documents |
| `OnSetText`'s diff mapping misplaces positions at a piece's edge | P9's cases put errors at the first and last column of a tag; the translator keeps code text identical |
| The translator behaves differently in Lua 5.1 and 5.5 (`%q` of control characters) | P9 compares both outputs on template_test's sources |
| Helix and Neovim send different change kinds (full vs incremental) | the documents module handles both; the client tests both |
| LuaLS sends requests to the editor (`workspace/configuration`, `client/registerCapability`), and responses must route back | the proxy forwards by id in both directions; P1 has a case where LuaLS asks the editor something |

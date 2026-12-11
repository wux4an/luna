# Spec: `luna lsp`

Status: **implemented** (2026-10-31); plan in [`tasks/archive/lsp/`](../../tasks/archive/lsp/). Map: [`tasks/tools-map.md`](../../tasks/tools-map.md)
(id `luna-lsp`).

## Objective

An editor that runs `luna lsp` shows what `luna lint` would say and formats
the way `luna fmt` does. It shows it live, as the user types, with luna's
codes and levels. It also understands `@std` and `@std.template` files
(`.lt`). Nothing is configured in the editor beyond starting the command,
and nothing is written into the project: Lua 5.1, `@std`, module paths,
lint levels and style all come from luna and `Luna.toml`, as for the
other commands.

The server is LuaLS (internals/specs/luals.md), the same one `luna lint` and
`luna fmt` use. luna sits between the editor and LuaLS. It configures
LuaLS, turns LuaLS's diagnostics into luna's, and answers formatting
itself. Everything else (completion, hover, go to definition,
references, rename, signature help, inlay hints, symbols) is LuaLS's,
passed through unchanged.

```
editor ──stdio── luna lsp ──pipes── LuaLS (luna's settings, luna's plugin)
                    │
                    ├─ diagnostics: LuaLS names → luna codes, levels, [lint]
                    ├─ formatting:  luna fmt's pipeline (same program, sorted requires)
                    └─ Luna.toml:   watched; a change reconfigures both
```

## Commands

```
luna lsp            # a language server on stdin/stdout (LSP 3.17, JSON-RPC)
luna lsp --stdio    # the same: the flag editors' clients add
```

- No other flags. Logs go to luna's cache (`<cache>/luals/lsp-<pid>/`);
  nothing is printed to stderr except a fatal error.
- Exit code 0 after the editor's `shutdown` and `exit`. Otherwise it is 1:
  stdin closed without `exit`, or LuaLS died. When LuaLS dies, the editor
  is told first (`window/showMessage`), so the editor can restart the
  server.

## Behavior

### Workspace and configuration

- The workspace is the editor's (`rootUri` or the first workspace
  folder). Its project is found as every command finds it: the nearest
  `Luna.toml` at or above the folder (internals/specs/project.md). Without
  one, the folder is a project-less directory, as for `luna lint`.
- LuaLS gets the settings `luna lint` gives it (`luals.settings`):
  - Lua 5.1, `@std` as the library and luna's plugin;
  - modules found where `luna run` finds them (the entry's directory and
    its `lib/`, from the project's root);
  - `[lint].globals`, and `[lint].exclude` plus `/build`, `/deps` and
    `.*` as ignored directories;
  - LuaLS's language from luna's (`LUNA_LANG`, as `luna lint`).

  The settings are written to a file in luna's cache and given with
  `--configpath`. That file takes precedence over the project's
  `.luarc.json` and the editor's own `Lua.*` settings for the keys luna
  sets. Other keys from those sources still apply.
- Editing luna's own repository, where `src/std` is the source of the
  library: `@std` resolves to the sources and no library is given, as
  in `luna lint` (`std_source`).
- **`Luna.toml` is watched.** When it changes, luna reloads it, rewrites
  the settings file (LuaLS reloads it by itself) and republishes every
  open file's diagnostics with the new levels. A `Luna.toml` that does
  not load is reported once (`window/showMessage`, with luna's error and
  code) and the last good configuration stays.

### Diagnostics (live)

- LuaLS diagnoses open files as they change and the workspace in the
  background, as it does in any editor. luna's own lints (the plugin's,
  L xx50+) run inside it, so they are live too.
- Each diagnostic becomes `luna lint`'s:
  - `code` is luna's code (`L3001`). A parser error is `L1000`
    (`parse-error`), as in `luna lint`.
  - `source` is `luna`.
  - `severity`: Error for `deny`, Warning for `warn`.
  - `allow` drops the diagnostic. LuaLS does not compute its own lints
    that are `allow` (`"None!"`, as `luna lint` does).

  Levels are those of `luna lint` without flags: the groups' defaults,
  then `[lint.levels]`. Files under `[lint].exclude` get no
  diagnostics.
- `codestyle-check` (L6007, pedantic, `allow` by default) is luna fmt run
  on the open file's text. When its level is not `allow`, it runs half a
  second after the last change. A file that would change gets one
  diagnostic at the first line that differs, as in `luna lint`.
- **Code actions.** LuaLS's actions keep working: the editor sends back
  diagnostics with luna's codes, and luna gives LuaLS the names it
  expects (`---@diagnostic disable-next-line: unused-local`). A luna
  lint with a fix (what `luna lint --fix` would apply) is also offered as
  a quick fix: "luna: <fix>".

### Formatting

- `textDocument/formatting` is answered by luna. It uses `luna fmt`'s
  pipeline on the document's current text: `[fmt]` over luna's style,
  the fixed point, the same-program check and `sort_requires`. The
  result is one edit of the whole document, or no edits when nothing
  changes. The editor's `tabSize`/`insertSpaces` are ignored: the style
  is the project's, as with gofmt.
- When luna fmt would leave the file alone, the request fails with luna fmt's message
  and code: the text does not parse (E0901), the result would be another
  program (E0902), or formatting does not settle (E0903). The editor
  shows it.
- Files under `[fmt].exclude` and templates get no edits.
- Range and on-type formatting are not offered: luna fmt formats whole
  files. luna removes them from LuaLS's capabilities.

### Templates (`.lt`, internals/specs/std-template.md)

- `*.lt` files are Lua to LuaLS (`files.associations`). luna's plugin
  replaces each template's text, as LuaLS sees it, with the Lua chunk
  that `@std.template` compiles it to (LuaLS's `OnSetText`). The chunk is
  given as **edits of the template**, not as a new text. The Lua code
  inside `<% %>`, `<%= %>` and `<%- %>` stays where it is, and the text
  around it becomes output calls. LuaLS maps every position through
  those edits. As a result, diagnostics, hover, completion, definitions
  and signature help inside a tag land on the template's own lines and
  columns.
- The edits come from `@std.template`'s own translator (one file, used
  by the module and by the plugin). What LuaLS sees is what runs.
- Typed inputs (`---@param`, already in the spec) become typed locals.
  **Helpers are declared** in the same block with `---@helper name
  type`. In the editor, `fmt` then has the type `std.fmt`. When
  compiling, `@std.template` refuses a declared helper that
  `opts.helpers` does not give:
  `page.lt:3: helper 'fmt' is not given (opts.helpers)`.
  ```
  <%
  ---@param title string
  ---@helper fmt std.fmt
  %>
  <p><%= fmt.number(price) %></p>
  ```
  With inputs declared, an undeclared name is `undefined-global` in the
  editor, as it is a compile error (`unknown name`) for @std.template.
- The template functions (`include`, `layout`, `escape`, `raw`) are typed
  in templates only. Today their stub (`template_env.lua`) declares them
  as globals, and it is installed in the library, so every project's
  LuaLS sees those globals. That changes: they become fields of a class
  (`std.template.env`) that the template's first line declares as
  locals.
- **The template's own errors are live too.** luna translates each open
  template as it changes and publishes what the translator refuses:
  an unclosed tag, a bad type of an input or a helper. These come with
  the code `template-error`, are merged with LuaLS's diagnostics for
  that file and are listed in the registry. When a template does not
  translate, the plugin gives LuaLS only its line breaks, so LuaLS
  reports nothing about HTML it would read as Lua. An unknown name needs
  no check of luna's: LuaLS's `undefined-global` already reports it.
- **Requests outside the code.** A request about a position in a
  template (hover, completion, definition, signature help, references,
  rename…) that is not inside a tag's code is answered by luna with no
  result, without asking LuaLS. The HTML around the tags is not Lua, and
  this is one rule for every method rather than one per method.
- Formatting a template does nothing (luna fmt formats Lua files).
  Semantic tokens are not given for templates: LuaLS's tokens for the
  generated text would colour the HTML as Lua. LuaLS edits (rename, code
  actions) that would touch the template's text rather than its code are
  dropped.

### Editors

A section per editor in `docs/start/editors.md`, linked from the README's
tour. No extension is published.
- **Neovim** (0.11+): `vim.lsp.config("luna", {cmd = {"luna", "lsp"}, filetypes = {"lua", "luatemplate"}, root_markers = {"Luna.toml", ".git"}})`,
  and `.lt` as the file type `luatemplate`.
- **Helix:** `languages.toml` with a `luna` language server for `lua`, and
  a `lua-template` language for `*.lt`.
- **VS Code:** any generic LSP client extension, with `luna lsp` as the
  command for `lua` and the `.lt` extension.
- For the HTML of templates, the docs show how to attach an HTML
  language server to `.lt` next to `luna lsp`, as templ's docs do with
  html-lsp. The editor runs both servers, and luna has no part in it.

Each configuration is tried by hand once (an item of the plan). The test
suite speaks LSP itself (below).

## Technical design

```
src/cmd/lsp/lsp.lua        the command: flags, start, the loop
src/cmd/lsp/rpc.lua        JSON-RPC framing (Content-Length), read and write
src/cmd/lsp/proxy.lua      the messages luna changes, in both directions; documents' text
src/cmd/lsp/workspace.lua  root, Luna.toml, the settings file, levels; the watch
src/cmd/lsp/format.lua     formatting and codestyle-check on a document's text
src/luals/plugin.lua       + OnSetText for .lt (through the template translator)
src/std/template/internal/translate.lua   the translator, shared by @std.template and the plugin
```

- **One process, two directions.** `@std.async` runs two tasks: the
  editor's messages (stdin) to LuaLS, and LuaLS's (its stdout) to the
  editor. LuaLS is a `process.spawn` with pipes; its reads already wait
  through async. Reading stdin needs a read that returns what is there:
  `fs.stdin:read(n)` is C stdio and blocks until it has `n` bytes, and its
  buffer hides data from `async.readable(0)`. luna's native part
  (`luna.cmd.native`, `src/cmd/run/run.c`) gains `read(fd, n)`: one
  `read(2)`, used after `async.readable(0)`. It is internal to luna and is
  not part of `@std`.
- **What is decoded.** Every message is decoded (`@std.json`). One that
  luna does not change is passed on as the bytes it came as.
  Requests luna answers itself (formatting) never reach LuaLS.
  Responses of LuaLS to requests luna changes (initialize's
  capabilities, code actions, semantic tokens and edits for `.lt`) are
  found by id. Measured in P1: decoding a completion response of
  LuaLS (58 items, 9 KB) takes 0.36 ms; encoding it, 1.3 ms.
- **Documents.** luna keeps the text of every open document from
  `didOpen`/`didChange` (full and incremental changes, UTF-16 positions).
  It needs that text to format and to run codestyle-check. Pending
  codestyle-checks are dropped when a newer change arrives.
- **Diagnostics.** luna keeps LuaLS's last `publishDiagnostics` per uri
  as LuaLS sent it, so a level change republishes without asking LuaLS.
  luna's L6007 diagnostic is added to the list before it is sent.
- **Formatting** uses `luna.cmd.fmt.format` (`files` on a temporary copy
  with the document's text, then `final`). One LuaLS script run per
  request, about 0.1 s.
- **Templates in the plugin.** The translator runs in LuaLS (Lua 5.5)
  and in luna (5.1). Its code is plain string handling that works on
  both, checked by both test suites. It returns the chunk as pieces with
  the source range each replaces. The plugin turns them into LuaLS's
  diffs, and `@std.template` concatenates them into the chunk.
  `template.to_lua` returns their joined text. Declarations (`---@param`,
  `---@helper`) become plain comments in the chunk, so LuaLS reads no
  annotation of nothing, and the inputs, helpers and template functions
  are typed locals on line 1.

## Testing strategy

- `tests/lsp/` (a new suite `lsp` in tests/run.sh): a client written in
  Lua (`lib/client.lua`). It spawns `luna lsp` with pipes and speaks LSP
  with a deadline on every read. Cases:
  - initialize: no range formatting in the capabilities;
  - didOpen of a file with an unused local and with a luna lint, then
    publishDiagnostics: codes L3001 and L xx50+, source `luna`,
    severities by level;
  - didChange: diagnostics follow the new text;
  - `[lint.levels]` allow/deny: dropped and Error;
  - a `Luna.toml` change while running: diagnostics republished with the
    new level;
  - formatting: the edit gives `luna fmt -`'s output, with sorted
    requires and `[fmt]` honoured;
  - formatting a file that does not parse fails with E0901;
  - codestyle-check enabled: one L6007 diagnostic, gone after formatting;
  - a code action of LuaLS (disable a diagnostic) on luna's code works;
  - a luna fix as a quick fix;
  - a `.lt` file: an undefined name inside a tag on its own line and
    column, a typed input's misspelled field, a declared helper's type
    in hover, no semantic tokens; an unclosed tag as `template-error`
    and no LuaLS diagnostic about the HTML; hover in the HTML answered
    with no result;
  - `shutdown`/`exit` give 0 and LuaLS is gone; stdin closed gives 1.
- Unit tests (`tests/build/unit/lsp_*_test.lua`): framing (split and
  joined messages, bad headers), UTF-16 incremental edits, diagnostics
  conversion, settings from a project.
- `tests/std/template_test.lua`: the pieces' concatenation is `to_lua`'s
  output for every case, the ranges cover the source, `---@helper`
  (types, missing helper error), and the class of template functions.
- Run with an empty environment, as every suite.

## Boundaries

- **Always:** luna's codes and levels exactly as `luna lint` gives them;
  formatting exactly as `luna fmt` gives it; LuaLS only through
  `luna.cmd.lib.luals`; every message through `t()`, with its six
  translations.
- **Ask first:** answering an LSP method that LuaLS answers today beyond the ones
  above; publishing an editor extension.
- **Never:** write into the project (no `.luarc.json`, no `.luna/`); edit
  LuaLS's files; run a LuaLS from the host's PATH; format with the
  editor's options.

## Success criteria

1. Neovim with only `cmd = {"luna", "lsp"}` shows `L3001` on an unused
   local as it is typed, and `:lua vim.lsp.buf.format()` gives the file
   `luna fmt` would write.
2. Changing `[lint.levels]` in `Luna.toml` changes the editor's
   diagnostics without restarting the server.
3. In a `.lt` file, a typo of a declared input's field is reported on
   the template's line and column, and hover on a declared helper shows
   its type.
4. Messages luna passes on cost it under 5 ms each (measured on a
   completion response of LuaLS for `@std.http.server`).
5. No file in the project is created or changed by running the server.

## Open questions

None. The user's answers of 2026-10-30 are below.

## Decisions

1. Diagnostics are live, as the user types (the user, 2026-10-30).
2. luna sits between the editor and LuaLS rather than handing the
   editor LuaLS with a settings file. LuaLS alone would give LuaLS's
   names instead of luna's codes, would format one pass of
   EmmyLuaCodeStyle with the project's `.editorconfig` (no fixed point,
   no same-program check, no sorted requires), and would not follow
   `Luna.toml`.
3. Templates are LuaLS's own `OnSetText` with edits, not a document luna
   rewrites: LuaLS maps positions back for every request, which luna
   would have to do per method. This is why the translator gives pieces
   with source ranges.
4. Helpers are declared in the template with `---@helper name type`,
   and @std.template checks them when compiling (the user, 2026-10-30;
   over a `Luna.toml` table or no check of globals).
5. Editors: documentation only, no extension (the user, 2026-10-30).
   Highlighting the HTML of `.lt` files is not part of this.
6. The template functions' stub becomes a class, which also takes
   `include`, `layout`, `escape` and `raw` out of the globals every
   project's LuaLS sees (the stub is in the installed library).
7. templ (github.com/a-h/templ, studied at the user's request on
   2026-10-30) is the same shape: `templ lsp` sits between the editor and
   gopls and answers formatting itself (`templ fmt`). It differs on
   positions. Templ sends gopls a generated `_templ.go` file and
   translates positions with a source map in each of about 40 methods
   (`proxy/server.go`, 1500 lines). LuaLS's `OnSetText` makes that
   unnecessary here (decision 3). Taken from templ:
   - the template's own errors, merged per file with the server's
     diagnostics (its `DiagnosticCache`);
   - requests outside code blocks are not passed to the server;
   - edits are kept only where they land in code;
   - an HTML language server is attached to template files in the
     editor, next to the main one.

   Not taken: preloading templates (LuaLS scans the workspace itself),
   an HTTP page to inspect the source maps (`template.to_lua` shows the
   chunk), and formatting templates.
8. LuaLS starts once the editor's `initialize` names the folder: its
   settings depend on the project, so what the editor sends before that
   waits (P2).
9. luna's plugin is trusted (`--trust_all_plugins=true`): LuaLS would ask
   the editor to trust it in every session, as the trust it keeps lives
   in the logs directory, which is a fresh one each time. The settings
   file names luna's plugin over any `.luarc.json`, so no other plugin is
   trusted by it (P2).
10. Messages are decoded whole (`@std.json`): measured in P1, a
    completion response of 9 KB decodes in 0.36 ms. One that luna does
    not change goes on as the bytes it came as.
11. Lists luna builds are marked `json.array`: an empty one would be
    `{}`, which LSP refuses where it wants `[]`.
12. In a template, the generated pieces between two pieces of code are
    one edit for LuaLS: an empty edit next to the code (the space after
    `<%=`) draws positions to it. The first line's locals (template
    functions, helpers, inputs) are used once at the end of LuaLS's text,
    for LuaLS only: an unused one would be reported at a place of the
    template that is not code. Unused declared inputs are therefore not
    reported (P9).
13. A template's own error is E0114 (`template-error`, E01xx: a syntax
    error), published as the template changes; LuaLS gets only its line
    breaks meanwhile (P10).
14. Found on the way and fixed apart: `child:wait(0)` of @std.process
    blocked until the child ended (P1), and `luna fmt` wrote a file
    shortened by EmmyLuaCodeStyle when the file did not compile in
    Lua 5.1, an unclosed string (P5).
15. Highlighting of templates without an extension (the user's question,
    2026-10-31): `.lt` uses ERB's and EJS's syntax, so tree-sitter's
    `embedded-template` grammar (in Helix, nvim-treesitter and Zed)
    parses it, with HTML injected around the tags and Lua inside. This
    is editor configuration only, in docs/start/editors.md. LSP semantic
    tokens would be the server's way, but Helix 25.01 has none, and
    LuaLS's tokens for a template's chunk would paint the HTML as Lua:
    tokens for the code alone are left for later.
16. The adversarial review (2026-10-31) found the following, all fixed in
    commits of their own, with tests:
    - LuaLS wrote `.luarc.json` into the project for some actions (mark
      a global, disable a lint in the workspace). The plugin keeps every
      such change in memory.
    - A NUL byte in a workspace file ended the server.
    - Excludes did not apply through a link.
    - Malformed messages ended the server, and TERM left its directory
      in the cache.
    - Formatting could answer for text that changed meanwhile
      (`ContentModified`).
    - In templates: columns after an adjacent tag, the code of the
      declaring block, empty tags, generated places in renames and
      references, whole-chunk requests (symbols, inlay hints, folds),
      and chunks that do not compile.

    What it leaves:
    - Renaming a declared input does not rename its `---@param` line,
      which is a comment.
    - An unused declared input is not reported (decision 12).
    - Writes to the editor block, which only a client that does not read
      while it writes would notice.
17. **The Windows flake of the suite, and what it was (2026-12-10).** In `quick-windows` a test sometimes failed with
    `child:write: stdin: broken pipe`, the server "ended with code 0 after 0.3 s, having written nothing". Two causes, both found
    with a stress test (`cycles` and `together` in tests/lsp/lsp_test.lua, three processes at once, 120 runs of 12 starts):
    - **The test client wrote to a server that had ended, correctly.** After `exit` the client keeps reading, as an editor does,
      and answers the requests LuaLS still sends (configuration, progress). `luna lsp` ends with 0 when it has read `exit` after
      `shutdown`, whatever LuaLS still asks, so the answer met a closed pipe. `luna lsp` was right; the client now drops the
      answer to a server request once `exit` was sent (`Client:send(message, quiet)`), as an editor does with a closed server.
    - **LuaLS died or hung at its start on Windows.** A server whose LuaLS stopped with code 1 (`script\pub\pub.lua:67: Duplicate
      channel 'task:4'`) or never answered. bee.lua's channels are socket pairs, which on Windows are found through a file made
      with `GetTempFileNameW(tmpdir, "bee", 1, ...)`: always `<temporary directory>\bee1.tmp`. Two LuaLS that start together write
      and read the same file, and connect to each other's port (an error, or a `select` without a limit). Fix: every LuaLS luna
      starts (`luna lsp`, `lint`/`--check`, `doc`, the scripts of `luna fmt`) has `TEMP` and `TMP` pointing to a directory of its
      own (its `run` directory; `luals.lua`'s `own_temp`), on Windows only. LuaLS's files are not touched. What is left: the
      workers of one `--check` share their parent's directory and start together; they have not been seen to collide.
    - `luna lsp` says why it ends on its own to stderr: the editor's input ended before `initialize`, LuaLS's output ended
      (with its exit code and the read's error). Evidence: 0 failures of 120 stress runs after the fix; before, 7, 4 and 7.
18. **The macOS flake of the suite: a change LuaLS never diagnosed (2026-12-10).** On the macOS runners only, about one cycle in
    fifty of `open (syntax error) → change (clean) → change (an unused local)` got no diagnostics for the last change, ever.
    - **Where.** The test client records the conversation, `LUNA_LSP_TRACE=<file>` makes luna lsp write a line per message where it
      moves it (read from the editor, written to LuaLS, read from LuaLS, written to the editor), and `LUNA_LUALS_LOG=<level>` gives
      LuaLS a log level and `--rpclog` (every message it reads and writes); a timeout in the client prints all three. In the
      failures (CI run 48638024696, both macOS runners, the sequence 200 times in one server) luna wrote the last change to LuaLS
      (`>luals didChange v105`), LuaLS received and applied it (`rpc recieve`, then `clearNodeCache`) two milliseconds after it
      published the empty list of the change before, and then said nothing. luna's proxy, the pipes and LuaLS's reader thread are
      out of it. Which `clear` closed it is not in the logs (a `clear` with nothing cached logs nothing): by then the workspace's
      diagnosis had been stopped and the opening never diagnosed (the workspace was loading), so it was a stale diagnosis of an
      earlier change; and that the fix ends the losses (below) tells a closed diagnosis from a timer that never fired.
    - **Why (LuaLS 3.19.2, provider/diagnostic.lua).** A change starts a diagnosis of its document, a coroutine with the id
      `diag:<uri>`; a newer change closes that id before it starts its own. But `clear`, which a diagnosis calls to publish an
      empty list, also does `await.close('diag:<uri>')`. Called from inside a diagnosis it takes the id away from the running one
      (v2's, publishing its empty list before its checks), which cannot be cancelled any more and goes on with its checks, each
      reading the document's current text. v3 arrives, its diagnosis takes the id and waits 0.1 s. If v2's `unused-local` check
      had run on v2's text, v2's other checks find nothing in v3's text, and v2's last `clear` closes v3's waiting diagnosis:
      nothing is published, nothing is logged. On Linux v2's checks end before v3 makes the round trip; on the macOS runners they
      overlap (the checks run in the order of their measured cost, so whether `unused-local` came first varies). Diagnoses with no
      id at all (of a document being opened, of the workspace, an editor's pull) are never cancelled, and their last `clear`
      erases what a newer change published; the trace also showed stale diagnoses publishing a newer text's results under an
      older version.
    - **Fix.** luna never edits LuaLS's files: its plugin applies `src/luals/fixes.lua` (installed beside it) to the modules LuaLS
      loaded. The `clear` a diagnosis calls closes only the diagnoses of that document that were already waiting when it started
      (as LuaLS means it: their text is not newer), never the running one nor one that started waiting later; so the running
      diagnosis keeps its id and the next change cancels it. `clear` outside a diagnosis is LuaLS's own. A refresh that was
      waiting and has started its own diagnosis since is left to finish (LuaLS would close it): closing running ones reopened
      a loss in review, and the cost is at worst the same text diagnosed twice. Applied once per process,
      in the server and in `--check`; LuaLS's log says so once (`luna: fix stale_diagnosis applied`, or why not), and a
      `fixes.lua` that fails never takes the plugin with it. Left as LuaLS has it, on purpose: the diagnoses that never had the
      id (of a document being opened, of the workspace, an editor's pull) are still not cancelled by a change, so one of them
      may still publish an older text's results after a newer change's (the fix only keeps them from closing that change's
      diagnosis). Giving them the id was tried and reviewed: a `clear` of the document from anywhere then closed the whole
      workspace diagnosis, and a pull request answered with an error.
    - **Guard.** tests/lsp/stale_diagnosis_test.lua runs tests/lsp/lib/stale_diagnosis.lua inside the installed LuaLS with its
      timers held, which makes the interleaving on every machine: LuaLS alone loses the change (`lost`, checked, so the day a LuaLS
      does not, the fix can go), with the fix it is diagnosed and v2's diagnosis stops there (cancelled); an opened document is diagnosed as many times with the fix as
      without (a `clear` that closed nothing would make it three); and a real `luna lsp`'s LuaLS log names the fix. The reproduction
      was found by widening the window in a scratch copy of LuaLS (a 10 ms sleep per check): on Linux v3 was then lost with the
      same `clear` closing it.
    - Found on the way: LuaLS's log moves from `service.log` to a per-workspace file once the editor names its folder (the
      client reads both); the settings file now has a directory of its own (`<run>/settings/`), because LuaLS watches its
      directory and its logs written there were a file event per line; the `debugger.lua` errors in the log are on every system
      (LuaLS's optional debugger, not installed) and harmless.

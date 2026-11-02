# Todo: `luna lsp`

- [x] **P1: pass-through** (native read, rpc framing, two tasks, LuaLS spawned; `lsp` suite; cost per message measured: 0.36 ms to decode 9 KB). Found on the way: `child:wait(0)` blocked (fixed in @std.process)
- [x] **P2: workspace** (root, project, settings shared with lint, capabilities; multi-file project resolves). LuaLS starts at initialize; luna's plugin trusted (`--trust_all_plugins`), or LuaLS asks the editor every session
- [x] **P3: diagnostics** (luna codes, source, levels, exclude, raw lists kept)
- [x] **P4: Luna.toml watched** (reload, settings file, republish, bad file reported once)
- [x] Checkpoint A: suites pass, Helix on a project, review with the user
- [x] **P5: documents and formatting** (UTF-16 edits; luna fmt's pipeline, E0901–E0903, exclude). Found on the way: luna fmt dropped code after an unclosed string (fixed)
- [x] **P6: codestyle-check live** (0.5 s after the last change, cancelled by newer changes)
- [x] **P7: code actions** (codes back to names; luna fixes as quick fixes)
- [x] Checkpoint B: every suite, review with the user
- [x] **P8: the template translator** (internal/translate.lua with pieces, `---@helper`, typed locals, env class)
- [x] **P9: the plugin and .lt** (associations, OnSetText diffs, failures blanked, 5.1 = 5.5)
- [x] **P10: the proxy for .lt** (template-error, requests outside code, edits filtered, no tokens/format)
- [x] Checkpoint C: every suite, bootstrap, review with the user
- [x] **P11: docs and editors** (internals/editors.md, README, AGENTS.md, maps; Helix by hand on a multi-file playground)
- [x] Adversarial review (fresh context): .luarc.json writes, NUL bytes, links, malformed messages, TERM, stale formatting, template places and columns fixed; plan archived

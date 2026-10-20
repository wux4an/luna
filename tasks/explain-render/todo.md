# Todo: `luna --explain` drawn on the terminal

- [x] **E1: highlighter** (src/cmd/lib/highlight.lua, from Lite XL)
- [x] **E2: renderer** (src/cmd/lib/markdown.lua)
- [x] **E3: `luna --explain`** (terminal: drawn; piped: Markdown)
- [x] **E4: tests** (tests/build/unit/term_markdown_test.lua, codes_test.lua on a pty)
- [x] Adversarial review (fresh context): 8 findings fixed with tests
- [ ] @std.markdown raises "nesting too deep" past ~1000 levels while its spec says parsing never fails (and decision: 5000 quotes render): a fix of its own

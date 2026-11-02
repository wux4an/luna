# Spec: `luna --explain` drawn on the terminal

Status: **implemented** (2026-10-19). Plan: [`tasks/explain-render/`](../../tasks/explain-render/).

## Objective

The explanations of the registry (internals/specs/luna-lint.md) are Markdown.
On a terminal, `luna --explain <code>` shows them as a document, in the
spirit of charm's glow, instead of the Markdown source:

- a colored band with the code, then its name, group and level;
- wrapped prose, with inline code colored;
- Lua blocks highlighted, in a gutter.

Piped or redirected, it prints the Markdown itself, as `rustc --explain`
does.

## Scope

Internal to luna's command line: `luna.cmd.lib.markdown` (the renderer)
and `luna.cmd.lib.highlight` (Lua's tokens). Neither is part of @std;
`luna doc` may reuse them later.

## Behavior

- The renderer walks @std.markdown's tree:
  - headings: h1 as a band, the others with their `#` marks;
  - paragraphs wrapped to the width (`tty.width`), with a margin of 2;
  - emphasis, strong, strikethrough and inline code;
  - lists (`•`, numbers, task boxes), quotes (`│`) and rules;
  - code blocks under their language and in a `│` gutter (Lua
    highlighted, never wrapped);
  - tables with a rule under the header;
  - links followed by their URL.
- Width: the terminal's columns, at most 100. Colors: the depth of
  `tty.colors(stdout)`. With depth 0 (`NO_COLOR`), the layout stays
  without escape codes.
- Safety: control characters in the text show as `^[`-style text, so an
  explanation (or any Markdown given to the renderer) never writes an
  escape sequence of its own.
- Styles use named colors, so the terminal's theme picks the shades,
  dark or light.

## Technical design

- `src/cmd/lib/highlight.lua` is adapted from Lite XL's tokenizer
  (`data/core/tokenizer.lua`) and its Lua syntax
  (`data/plugins/language_lua.lua`). Both are MIT-licensed, credited in
  the file's header. Its token types are Lite XL's. What changed:
  - Lua 5.1, no `goto`;
  - byte positions instead of Lite XL's string extensions;
  - the whole text at once, with no editor state;
  - long brackets with `=` levels;
  - a keyword before `(` stays a keyword.
- `src/cmd/lib/markdown.lua` is the renderer; `src/cmd/explain/explain.lua`
  draws the header and calls it when stdout is a terminal.

## Testing

- `tests/build/unit/term_markdown_test.lua` covers:
  - the token kinds;
  - the tokens joining to the input, for odd inputs and random bytes;
  - the whole layout at depth 0;
  - escapes from the document neutralized;
  - styles at depth 16.
- `tests/build/unit/codes_test.lua` runs `luna --explain` on a
  pseudo-terminal (tests/std/tty_data's helper), where it is colored
  with no Markdown fences, and piped, where it is the Markdown with no
  escape codes.

## Decisions

1. Internal, not a module of @std (the user, 2026-10-19: "the
   highlighting is for this in particular").
2. Lite XL's Lua rules (Lua patterns only) over a regex-based
   highlighter: no @std.regex in luna's command line for colors.
3. The adversarial review (2026-10-19) found:
   - C1 controls and bytes that are not UTF-8 passing (or raising): now
     shown as `<U+009B>` and `\xFF`;
   - lines wider than the width (h1, tables, deep nesting, the margin,
     code spans): h1 wraps in its band, a table too wide becomes
     `header: value` lines, nesting stops indenting when no room is
     left, the margin is at most a quarter of the width, code spans
     break at spaces;
   - a quadratic highlighter: now linear;
   - a parse that raises when nesting is too deep: the text is shown as
     it is.

   Each case has a regression test.

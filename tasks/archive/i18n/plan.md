# Plan: `@std.i18n`, @std.cli and luna in other languages

Spec: [`internals/specs/std-i18n.md`](../../internals/specs/std-i18n.md) (ids
`std-i18n`, `cli-i18n`, `luna-i18n`).

## Approach

```
deps.lock [cldr] ──▶ build/cldr/plurals.xml ──scripts/xmake/cldr.lua──▶ src/std/i18n/internal/plural.lua (generated)
                                                                              │
src/std/i18n/i18n.lua (new, t, locale, check) ◀───────────────────────────────┘
        │
        ├──▶ @std.cli: its text through t, catalogs in internal/; cli.app{i18n = t}
        │
        └──▶ luna: src/i18n/<lang>.lua (luna.i18n.<lang>), luna.cmd.lib.i18n
             (LUNA_LANG, else the system's), every message of src/cmd/ as t("…")
```

- `@std.i18n` is a Lua module (no native core): catalogs are tables, the
  width is `@std.utf8.width`, the locale comes from `@std.env`.
- Plural rules are generated, not written: CLDR's rule language
  (`v = 0 and i % 10 = 2..4 and i % 100 != 12..14`) becomes Lua
  expressions over the operands `n i v w f t e`, one function per rule
  group, a table from locale to function. The tests check every locale
  against CLDR's own `@integer`/`@decimal` samples.
- `i18n.check` finds the source texts by reading the source files with a
  small Lua lexer (strings, long strings, comments) and taking the first
  literal argument of calls to the translator's names (`t` by default).
- English is the key everywhere, so changing a message in the code makes
  its translations "extra" and the English "missing": the check catches
  every stale translation.

## Order and checkpoints

1. CLDR data and the generator (T1), then the module (T2), then its
   check (T3): `@std.i18n` is usable and tested alone.
2. @std.cli (T4): every app gets translated usage errors and help.
3. luna (T5): the embedded catalogs, the translator, every message.
   Checkpoint: every suite, `xmake bootstrap` (the embedded Lua changed).
4. Docs (T6).

## Risks

| Risk | Mitigation |
|---|---|
| A Spanish text cannot fit in the English width | Rephrase (shorter words, abbreviations used in Spanish CLIs); if one truly cannot, stop and ask (the spec has no exception) |
| The generated `plural.lua` must exist before luna embeds `src/std/` | generated in `deps.prepare()`, which runs before the module list is read, as `unicode.lua` and `psl.lua` are |
| Lua numbers lose visible fraction digits (`1.0` is `1`) | `n` may be a string; documented; CLDR's decimal samples are tested as strings |
| Help text is built in pieces (columns, wrapped paragraphs) | translate whole messages before layout; @std.cli measures what it prints, so narrower text keeps the layout |
| The suites' expected outputs are English | tests run with an empty environment (no `LANG`): they keep English; Spanish has its own cases |
| `@std.test`'s per-test lines also appear in `luna test` | in scope of T5 only if they are luna's text (the summary is); `@std.test`'s own output follows in T5 if it reads the locale, decided while doing it |

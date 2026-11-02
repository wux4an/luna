# Spec: `@std.i18n` and luna in other languages

Status: **implemented** (2026-10-19). Plan and tasks: `tasks/archive/i18n/`. Order:
[`tasks/roadmap.md`](../../tasks/roadmap.md) (before `luals`).

## Capability map

| id | Responsibility | Depends on |
|---|---|---|
| `std-i18n` | Catalogs, the locale from the environment, placeholders, plurals, and `@std.i18n.check`: missing or extra entries, placeholders that differ, translations wider than their source | std-utf8 |
| `cli-i18n` | @std.cli's own text (usage, help headings, errors) in every language it ships, and an app's text through its catalogs | std-i18n, std-cli |
| `luna-i18n` | luna's command line (help, errors, reports of run/build/test/init and every command after) through `@std.i18n`; Spanish first | cli-i18n |

Build order: std-i18n → cli-i18n → luna-i18n. One spec, three plans' worth
of tasks.

## Objective

luna speaks the user's language, and so can every program written with
it, with one rule that keeps the terminal tidy: **a translation takes the
same space as its source.** English is the source, written in the code;
a translation has the same number of lines and no line wider than the
English's plus 25 % (rounded up, at least 2 columns), so help screens,
tables and reports keep their shape in every language. A test enforces it, for luna's catalogs and for
any program's (`@std.i18n.check`).

```lua
local i18n = require("@std.i18n")

local t = i18n.new({
    es = require("locales.es"),   -- { ["{n} file"] = {one = "{n} archivo", other = "{n} archivos"}, ... }
})

print(t("Hello, {name}!", {name = "Ana"}))  -- ¡Hola, Ana!   (LANG=es_PA.UTF-8)
print(t.plural("{n} file", "{n} files", 3))  -- 3 archivos
print(t.locale)                              -- es-PA
```

```lua
-- tests/locales_test.lua
test("translations fit", function()
    test.eq(require("@std.i18n.check")({es = require("locales.es")}, {source = "src"}), {})
end)
```

## Scope

**In:** `@std.i18n`; @std.cli translated and able to translate an app;
luna's own command line in English and Spanish; the width rule and its
check.

**Out:** numbers, dates and currencies per locale (later, with
`@std.datetime` and `@std.fmt`); `@std` error messages (`nil, message,
code`): they are for developers and logs, and `code` is what programs
branch on; LLVM's diagnostics (`luna cc`); right-to-left scripts.

## `@std.i18n`

| Function | Behavior |
|---|---|
| `i18n.new(catalogs, opts?)` | A translator `t`. `catalogs`: language tag → table of source text → translation. `opts.locale`: a tag or a list of tags (default: `i18n.locale()`); `opts.source`: the language of the source text (`"en"`) |
| `t(text, values?)` | The translation of `text` for the best catalog, else `text` itself; `{name}` placeholders replaced from `values` (`{{`/`}}` are braces) |
| `t.plural(one, other, n, values?)` | A plural, keyed by the singular: the catalog's entry is a table of CLDR categories (`one`, `few`, `many`, `other`…) chosen by the language's rule for `n`; in the source language, `one` or `other` by its rule. `{n}` is `n` unless `values.n` says otherwise |
| `t.locale`, `t.language` | The tag chosen (`es-PA`) and the catalog used (`es`, or the source) |
| `i18n.plural(tag, n)` | The CLDR category of `n` in a language (`"one"`, `"few"`, `"other"`…); a tag CLDR does not know falls back to its language, then to `"other"` |
| `i18n.locale(getenv?)` | The user's locales, best first, from `LC_ALL`, `LC_MESSAGES`, `LANG` (`es_PA.UTF-8` → `{"es-PA", "es"}`; `C`/`POSIX` → `{}`) |
| `require("@std.i18n.check")(catalogs, opts?)` | A list of problems, empty when all is well: an entry missing or extra (with `opts.source`, the files whose `t("…")` calls give the source texts), placeholders that differ, a plural without `other`, **a line wider than its source allows or a different number of lines** (`utf8.width`, placeholders not counted): the source's width + `opts.tolerance` (0.25, rounded up, at least 2 columns; 0 is strict). `opts.width = false` turns the width rule off |

- Choosing a catalog: each of the user's tags, then its language alone
  (`es-PA`, `es`), the first that has a catalog; none → the source text.
- Plural rules for every language CLDR has (48.2, about 220 locales in
  40 rules), generated at build time from CLDR's `plurals.xml` (pinned in
  `scripts/deps.lock`) into Lua; `n` is a number or a decimal string
  (`"1.50"` keeps its visible fraction digits, which some rules read). A
  catalog may bring its own rule (`plural = function(n) … end`).
- A missing entry or a missing placeholder value never raises: the
  source text is shown (a program is never broken by a translation).
  `@std.i18n.check` is where they fail.
- Catalogs are Lua tables, so `luna build` sees them through `require`
  and a binary carries only the languages its program requires.

## @std.cli

- Its own text (`Usage:`, `Options:`, `Run 'x --help' for usage.`, its
  errors and prompts) goes through `@std.i18n` with catalogs inside
  @std.cli, every one meeting the width rule.
- `cli.app(name, description, {i18n = t})`: @std.cli's own text follows
  the app's translator's language, whatever the app's source language
  (an app written in Spanish shown to a German user without a German
  catalog speaks Spanish, and so does @std.cli: one language on the
  screen); without one, the locale of the app's environment. The
  language of a run is kept per @std.async task, so tasks running apps
  at once each keep theirs. The app translates its own text where it declares it
  (`app:command("add", t("Add a note"), …)`), so `@std.i18n.check` finds it.
- `App:docs` and `App:help` use their app's translator, else English:
  generated docs are the same on every machine. `cli.parse` and the
  prompts outside a run use the process's language.
- `cli.prompt.confirm` takes the answers of the language without
  accents and in any case (`si`, `SÍ`, `NÃO`, `nao`), and always `y`,
  `yes`, `n`, `no`.

## luna

- Every message luna prints about itself, in `src/cmd/`, is `t("…")` with
  the English in the code (AGENTS.md: the repository stays in English);
  luna's catalogs are `src/i18n/<lang>.lua` (embedded as
  `luna.i18n.<lang>`), a level above `src/cmd/`: they are luna's, not
  only its command line's. The Romance languages ship with the first
  version: Spanish (`es`), Portuguese (`pt`), French (`fr`), Italian
  (`it`), Romanian (`ro`) and Catalan (`ca`); a language is added by
  adding its file. @std's catalogs live in their
  modules (`src/std/cli/…`), since binaries carry them.
- luna's language: `LUNA_LANG` when it is set (`LUNA_LANG=es luna build`),
  else the system's (`LC_ALL`, `LC_MESSAGES`, `LANG`). `LUNA_LANG` is
  luna's only: programs read the system's locale (or pass
  `opts.locale`).
- English is the code's own text, so it has no catalog: it is what luna
  shows when no catalog matches, and `LUNA_LANG=en` asks for it over a
  system in another language. `luna --help` lists `LUNA_LANG` and `LANG`
  with its other environment variables.
- What luna passes through untranslated: the program's own output, the
  compiler's diagnostics, file paths, flag names and values.
- The few messages in C (fatal errors before the Lua state exists, in
  `src/cmd/main.c` and the runtime) stay in English.

## Testing strategy

- `tests/std/i18n_test.lua`: locale parsing and negotiation, placeholders,
  every plural rule against CLDR's examples, `check` on catalogs built to
  break each rule (also as a built binary, as every std test).
- `tests/std/cli_test.lua`: help and errors in Spanish with
  `LANG=es_ES.UTF-8`, the same layout as in English (same lines, same
  column positions).
- `tests/build/unit/i18n_test.lua`: `@std.i18n.check` over luna's catalogs
  and @std.cli's, with `source = "src/cmd"`: no missing entry, nothing
  wider than its English allows.
- The existing tests run with an empty environment (no `LANG`): they keep
  seeing English.

## Boundaries

- **Always:** English in the code; every translation checked by
  `@std.i18n.check` in the tests.
- **Ask first:** a new language in luna; a translation that cannot fit
  even with the tolerance (the rule has no per-entry exception).
- **Never:** translate error codes, flag names or anything a script may
  parse; let a missing translation raise.

## Success criteria

1. `LANG=es_ES.UTF-8 luna --help` (and `LUNA_LANG=es` over `LANG=C`), `luna build --help` and a usage error
   are in Spanish, and no help takes more lines than in English (a
   wrapped paragraph may take fewer).
2. `@std.i18n.check` passes on luna's and @std.cli's catalogs; it reports each
   kind of problem on purpose-made catalogs.
3. A binary built from a program with a Spanish catalog shows Spanish
   under `LANG=es_*`, and carries no catalog it does not require.
4. With no `LANG` (the tests' empty environment) nothing changes.

## Decisions

1. The same number of lines, and no line wider than the source's + 25 %
   (rounded up, at least 2 columns). First "never wider" (the user,
   2026-10-19); measured on @std.cli's six catalogs, 208 of 420 natural
   translations were wider (Romance languages run 15–30 % longer), so the
   user chose the tolerance; with it, 56 needed a shorter wording.
2. `LUNA_LANG` overrides the system's locale for luna; the default is
   the system's (`LANG=es_ES.UTF-8` gives Spanish).
3. luna's catalogs in `src/i18n/` (the user's `src/locales/` sketch
   renamed), Lua tables.
4. English is the key: no message ids to keep in sync with the code.
5. luna ships the Romance languages (es, pt, fr, it, ro, ca) at once;
   plural rules cover every CLDR language, for programs (the user,
   2026-10-19).
6. Luna.toml's errors come from @std.schema: luna passes its own
   messages (`unknown key`, `must be a string`…), so they are
   translated; what @std.schema says by itself stays English until it
   takes catalogs too.
7. A help row near the terminal's width wraps when its translation is
   longer: the catalogs are written so that no help gets more lines
   (tests/build/unit/i18n_test.lua checks every command's help).
8. The check is a module of its own, `@std.i18n.check`: as a function of
   `@std.i18n` its lexer, @std.fs and @std.utf8 went into every binary
   that translates (478 KB against 267 KB with `-O size`; found by an
   adversarial review).
9. The check finds texts that are literals, joined with `..` or not, in
   calls `t("…")`, `t "…"`, `t [[…]]` and `t.plural("…", "…", …)`;
   `t(("…"))`, `t{…}` and texts built at run time are not seen (a
   trade-off, from the adversarial review: such a call is rare and the
   tests catch what it hides as "not in the source").

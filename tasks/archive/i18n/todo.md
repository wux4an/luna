# Todo: i18n

Every task: a failing test first, the suites it touches green
(`sh tests/run.sh std:i18n`, `std:cli`, `build`, also as a binary), one
commit.

- [x] **T1: CLDR plural rules** (scripts/deps.lock, scripts/xmake/cldr.lua, scripts/xmake/deps.lua, .gitignore)
  - Acceptance: `[cldr]` pins CLDR 48.2's core.zip (plurals.xml and its
    license) into `build/cldr/`; the generator writes
    `src/std/i18n/internal/plural.lua` (gitignored, rewritten only when
    it changes): a function per rule group, every locale mapped.
  - Verify: `tests/std/i18n_test.lua` checks every locale against every
    sample of plurals.xml (integers and decimals as strings).
- [x] **T2: the module** (src/std/i18n/i18n.lua, tests/std/i18n_test.lua)
  - Acceptance: `i18n.new`, `t(text, values)`, plurals, `t.locale`,
    `t.language`, `i18n.locale()` (LC_ALL, LC_MESSAGES, LANG; C/POSIX),
    negotiation tag → language → source; never raises on a missing entry
    or value; annotations and examples.
  - Verify: the std test, also as a built binary.
- [x] **T3: `i18n.check`** (src/std/i18n/i18n.lua, tests/std/i18n_test.lua)
  - Acceptance: missing and extra entries (source files scanned for
    `t("…")`, other names by option), placeholders that differ, a plural
    without `other`, lines wider than the source or a different number of
    lines; `width = false`.
  - Verify: a catalog made to break each rule reports exactly that.
- [x] **T4: @std.cli** (src/std/cli/cli.lua, src/std/cli/internal/*, tests/std/cli_test.lua)
  - Acceptance: its own text through `@std.i18n` with a Spanish catalog;
    the Romance languages too (es, pt, fr, it, ro, ca);
    `cli.app{i18n = t}` translates an app's help; help in Spanish has the
    same lines and no wider line than in English.
  - Verify: cli tests with the locale set by option, catalogs checked.
- [x] **T5: luna** (src/i18n/{es,pt,fr,it,ro,ca}.lua, xmake.lua embedding, src/cmd/lib/i18n.lua, src/cmd/**, tests/build/unit/i18n_test.lua, tests/run/)
  - Acceptance: `LUNA_LANG` over the system's locale; every message of
    `src/cmd/` through `t`; `luna.i18n.<lang>` embedded for es, pt, fr,
    it, ro, ca; the user's
    `src/locales/` moved to `src/i18n/`.
  - Verify: `i18n.check` over luna's catalogs with `source = "src/cmd"`;
    `LANG=es_ES.UTF-8 luna --help`, `luna build --help`, a usage error in
    Spanish with the English layout; no `LANG` → English.
- [x] Checkpoint (every suite, bootstrap, review)
  - 2026-10-19: tests/run.sh all green (cross included); xmake bootstrap: gen 2 == gen 3, quick tests green.
- [x] **T6: docs** (AGENTS.md, README.md, the spec; plan archived)

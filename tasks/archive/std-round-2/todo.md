# Tasks: `@std` round 2

Plan: [`plan.md`](plan.md). Each task: failing test first, `xmake smoke`
green and a commit. Tasks that touch what is linked into luna also need
`xmake bootstrap`. Every `tests/std/*_test.lua` also runs as a binary on
the three targets.

- [x] **T1: specs and plan**
  - Files: `internals/specs/std-{text,semver,mime,shlex,ini,fmt,csv,dotenv,html,template,yaml,xml,markdown,json-plus,toml-encode}.md`, `tasks/`. (S)

- [x] **T2: `@std.text`**
  - Acceptance: every function of the spec; width-aware and Unicode-aware; unified diff.
  - Verify: `tests/std/text_test.lua`.
  - Files: `src/std/text/`, tests. (M)

- [x] **T3: `@std.semver`**
  - Acceptance: SemVer 2.0.0 precedence, node-semver ranges and prerelease rule, increments.
  - Verify: `tests/std/semver_test.lua`.
  - Files: `src/std/semver/`, tests. (M)

- [x] **T4: `@std.mime`**
  - Acceptance: mime-db fetched and generated into C; lookups as `mime-types`; Content-Type parse/format.
  - Verify: `tests/std/mime_test.lua`; `xmake bootstrap`.
  - Files: `src/std/mime/`, `scripts/xmake/mimedb.lua`, `scripts/deps.lock`, `xmake.lua`, tests. (M)

- [x] **T5: `@std.shlex`**
  - Acceptance: POSIX split, quote, join; round trips.
  - Verify: `tests/std/shlex_test.lua`.
  - Files: `src/std/shlex/`, tests. (S)

- [x] **T6: `@std.ini`**
  - Acceptance: decode/encode; round-trip documents that keep comments and order.
  - Verify: `tests/std/ini_test.lua`.
  - Files: `src/std/ini/`, tests. (M)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T7: `@std.fmt`**
  - Acceptance: `format`/`printf` with `%v`/`%q`/any `%s`, columns; `inspect`; bytes, number, ordinal, plural, table.
  - Verify: `tests/std/fmt_test.lua`.
  - Files: `src/std/fmt/`, tests. (M)

- [x] **T8: `@std.csv`**
  - Acceptance: RFC 4180 and dialects, records, streaming rows and writer; csv-spectrum fetched.
  - Verify: `tests/std/csv_test.lua`.
  - Files: `src/std/csv/`, `scripts/deps.lock`, tests. (M)

- [x] **T9: `@std.dotenv`**
  - Acceptance: every quoting and expansion form; `load` with override rules.
  - Verify: `tests/std/dotenv_test.lua`.
  - Files: `src/std/dotenv/`, tests. (S)

- [x] **T10: recursive sources for native modules**
  - Acceptance: `.c` under `deps/<lib>/` compiled recursively in xmake, the bootstrap and `luna build`.
  - Verify: unit test of `runtime`'s source list; `xmake bootstrap`.
  - Files: `xmake.lua`, `src/build/runtime.lua`, `tests/build/unit/`. (S)

- [x] **T11: `@std.html` parsing and reading**
  - Acceptance: lexbor fetched (only the needed modules); escape/unescape; parse, fragment, navigation, attributes, text, serialization, selectors; html5lib cases fetched.
  - Verify: `tests/std/html_test.lua`; `xmake bootstrap`.
  - Files: `src/std/html/`, `scripts/deps.lock`, tests. (L)

- [x] **T12: `@std.html` changes**
  - Acceptance: every change method; node lifetime across GC.
  - Verify: `tests/std/html_test.lua`.
  - Files: `src/std/html/`, tests. (M)

### Checkpoint 2
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T13: `@std.template`**
  - Acceptance: syntax, escaping, whitespace control, helpers, includes and layouts (loader, embed), cycles, lines 1:1.
  - Verify: `tests/std/template_test.lua`.
  - Files: `src/std/template/`, tests. (M)

- [x] **T14: `@std.template` LuaLS friendliness**
  - Acceptance: declared inputs (annotations), unknown names at compile time (native scanner), `to_lua`, helpers stub.
  - Verify: `tests/std/template_test.lua`; `xmake bootstrap`.
  - Files: `src/std/template/`, tests. (M)

- [x] **T15: `@std.yaml` decoding**
  - Acceptance: libyaml fetched; Core Schema; anchors (shared), merges, tags, multi-document, int64; YAML test suite selection.
  - Verify: `tests/std/yaml_test.lua`; `xmake bootstrap`.
  - Files: `src/std/yaml/`, `scripts/deps.lock`, tests. (L)

- [x] **T16: `@std.yaml` encoding**
  - Acceptance: deterministic block output, quoting rules, round trips.
  - Verify: `tests/std/yaml_test.lua`.
  - Files: `src/std/yaml/`, tests. (M)

- [x] **T17: `@std.xml`**
  - Acceptance: expat fetched; tree, SAX, queries, encode; hostile documents rejected; W3C selection.
  - Verify: `tests/std/xml_test.lua`; `xmake bootstrap`.
  - Files: `src/std/xml/`, `scripts/deps.lock`, tests. (L)

### Checkpoint 3
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T18: `@std.markdown`**
  - Acceptance: md4c fetched; tree, Lua renderer, safe defaults, heading ids, front matter; every CommonMark example.
  - Verify: `tests/std/markdown_test.lua`; `xmake bootstrap`.
  - Files: `src/std/markdown/`, `scripts/deps.lock`, tests. (L)

- [x] **T19: `@std.json` decoder, JSONC, JSON Lines, int64**
  - Acceptance: luna's decoder (round 1 tests unchanged), JSONTestSuite, comments, lines, int64.
  - Verify: `tests/std/json_test.lua`; `xmake bootstrap`.
  - Files: `src/std/json/`, `scripts/deps.lock`, tests. (L)

- [x] **T20: `@std.toml` encode and int64**
  - Acceptance: deterministic encode, markers, round trips with tomlc17, int64 decoding.
  - Verify: `tests/std/toml_test.lua`; `xmake bootstrap`.
  - Files: `src/std/toml/`, tests. (M)

- [x] **T21: documentation**
  - Acceptance: AGENTS.md, README's `@std` table and status; specs marked implemented with their decisions; plan archived.
  - Files: `AGENTS.md`, `README.md`, `internals/specs/`, `tasks/`. (S)

### Final checkpoint
- [x] Every spec's success criteria met
- [x] `xmake smoke` and `xmake bootstrap` green

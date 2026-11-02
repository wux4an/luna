# Plan: `@std` round 2 — text and formats

Map: [`std-2-text.md`](../std-maps/std-2-text.md). Specs:
[`std-text`](../../../internals/specs/std-text.md), [`std-semver`](../../../internals/specs/std-semver.md),
[`std-mime`](../../../internals/specs/std-mime.md), [`std-shlex`](../../../internals/specs/std-shlex.md),
[`std-ini`](../../../internals/specs/std-ini.md), [`std-fmt`](../../../internals/specs/std-fmt.md),
[`std-csv`](../../../internals/specs/std-csv.md), [`std-dotenv`](../../../internals/specs/std-dotenv.md),
[`std-html`](../../../internals/specs/std-html.md), [`std-template`](../../../internals/specs/std-template.md),
[`std-yaml`](../../../internals/specs/std-yaml.md), [`std-xml`](../../../internals/specs/std-xml.md),
[`std-markdown`](../../../internals/specs/std-markdown.md), [`std-json-plus`](../../../internals/specs/std-json-plus.md),
[`std-toml-encode`](../../../internals/specs/std-toml-encode.md). Tasks: [`todo.md`](todo.md).

## Architecture decisions

1. **Third-party C through `scripts/deps.lock`**, as in round 1: libyaml,
   expat, md4c, lexbor (only `core`, `dom`, `ns`, `tag`, `html`, `css`,
   `selectors` and the POSIX port), mime-db (JSON, turned into C).
2. **Recursive module sources.** lexbor keeps its `.c` files in
   subdirectories: a native module compiles every `.c` under
   `deps/<lib>/` recursively, in xmake, in the bootstrap and in `luna
   build` (which already walks recursively), with `deps/<lib>/` as the
   include path. Done once, before `html`.
3. **Generated tables** follow `scripts/xmake/unicode.lua`'s pattern: a
   generator run by the `deps` target, a stamp with the input's and the
   generator's sha256, a header written only when its content changes
   (`mime`'s table).
4. **Test corpora are fetched, not committed** (CommonMark's `spec.txt`,
   html5lib tree-construction tests, JSONTestSuite, csv-spectrum, the
   YAML test suite, W3C XML conformance cases): pinned in
   `scripts/deps.lock` with `dest` under `build/testdata/`, read by the
   tests from the repository root as `utf8_test.lua` reads
   `NormalizationTest.txt`. Where a corpus is large, the test runs a
   documented selection.
5. **Lua first.** `text`, `semver`, `shlex`, `ini`, `fmt`, `csv` and
   `dotenv` are Lua modules; native code only where a library or the
   bytecode is needed (`mime`'s table, `html`, `template`'s name scanner,
   `yaml`, `xml`, `markdown`, `json`'s decoder, `toml`'s int64).
6. **`template`'s name scanner** is its own small native function over
   Lua 5.1's `Proto` (as `src/core/compiler.c` does for `luna build`):
   std modules cannot link luna's core.
7. Every test file runs as a binary on the three targets.

## Dependency graph

```
T2 text ─┬─ T7 fmt
         └─ (html slugs, markdown heading ids)
T3 semver, T4 mime (mime-db + generator), T5 shlex, T6 ini     (independent)
T7 fmt ─ T8 csv, T9 dotenv
T10 recursive sources ─ T11 html read ─ T12 html changes
T13 template ─ T14 template LuaLS (native scanner, to_lua, stub)
T15 yaml decode ─ T16 yaml encode ─ T18 markdown (front matter needs yaml and toml)
T17 xml
T19 json decoder (JSONC, lines, int64), T20 toml encode + int64
all ─ T21 docs
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| lexbor's size in binaries that use `html` | Medium | Only the needed modules; measure the binary; document the cost |
| lexbor's object lifetime vs Lua's GC (nodes of a freed document) | High | Nodes hold a reference to their document; tests that drop documents and collect while nodes live |
| YAML 1.2 typing on a 1.1 parser | Medium | Scalars resolved by luna; the Core Schema table tested value by value |
| A new JSON decoder regressing round 1 behavior | Medium | The existing json tests unchanged + JSONTestSuite |
| Template compile-time name checks missing a case (`_ENV`-like tricks, `getfenv`) | Low | Document: names are checked on direct global reads/writes; `getfenv`/`setfenv` are not visible in templates |
| Corpora downloads making tests depend on the network | Low | Fetched by `xmake` like the UCD; cached in `.downloads/` |

## Checkpoints

- After T6: text, semver, mime, shlex, ini; smoke + bootstrap.
- After T12: fmt, csv, dotenv, html; smoke + bootstrap.
- After T17: template, yaml, xml; smoke + bootstrap.
- After T21: markdown, json, toml, docs; smoke + bootstrap.

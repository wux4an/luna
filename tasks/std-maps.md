# `@std`: capability maps of every round

The complete standard library, split into rounds. Each map lists its
modules (stable ids), what they depend on and the build order; once a map
is approved, each module gets its spec in `docs/specs/` and the round its
`plan.md`/`todo.md`, as usual.

Already done: `cc`, `test`, `json`, `toml`, `embed`, `path`, `fs` (with
`watch`), `env`, `time`, `process` (docs/specs/std*.md), and rounds 1–4:
their maps are in `archive/std-maps/`, their plans in `archive/`. Rounds
5 and 6 are for pre-release 2.

| Round | Map | Modules | Status |
|---|---|---|---|
| 1 | [`std-1-data.md`](archive/std-maps/std-1-data.md) | bit, int64, bytes, encoding, hash, utf8, random, uuid, crypto, password | done (plan in `archive/std-round-1/`) |
| 2 | [`std-2-text.md`](archive/std-maps/std-2-text.md) | text, fmt, semver, csv, ini, dotenv, yaml, xml, html, markdown, template, mime, shlex, toml/json additions | done (plan in `archive/std-round-2/`) |
| 3 | [`std-3-toolbox.md`](archive/std-maps/std-3-toolbox.md) | tablex, iter, collections, class, schema, math, pattern, serialize, datetime, peg, regex, signal, tty, log, cli, test additions, bench | done (plan in `archive/std-round-3/`) |
| 4 | [`std-4-network.md`](archive/std-maps/std-4-network.md) | async, signal (with async), net, tls, url, compress, http (WebSocket inside), archive, sqlite, sql | done (plans in `archive/std-*/`) |
| 5 | [`std-5-gui.md`](std-5-gui.md) | gui (Nuklear, CPU, X11 protocol) | draft, pre-release 2 |
| 6 | [`std-6-proposed.md`](std-6-proposed.md) | ffi, image, array, frame | proposal (open questions), pre-release 2 |

## Cross-round dependencies

```
round 1 (bytes, int64, utf8, crypto) ─┬─ round 2 (formats)
                                      ├─ round 3 (toolbox: tty, cli)
                                      └─ round 4 (net, tls, http, sqlite)
round 3 (tty) + round 4 (async) ─── round 5 (gui)
round 1 + rounds 2–4 ─────────────── round 6 (ffi, image, array, frame)
```

## Third-party C, all fetched through `scripts/deps.lock`

| Round | Dependencies |
|---|---|
| 1 | TF-PSA-Crypto (Mbed TLS 4.x), Monocypher, crypt_blowfish, xxHash, Unicode Character Database |
| 2 | libyaml, expat, md4c, lexbor, mime-db |
| 3 | LPeg, PCRE2, IANA tzdata |
| 4 | Mbed TLS 4.1 (TLS), Mozilla's CA bundle, zlib, brotli, zstd, llhttp, nghttp2, the Public Suffix List, SQLite |
| 5 | Nuklear, stb_truetype, a default font |
| 6 | stb_image/stb_image_write (and libwebp, if selected) |

## After @std (roadmap)

`luna task` → dependencies (`luna add`, `tidy`, `Luna.lock`; maybe
LuaRocks) → the CLI framework (luna's CLI on `@std.cli`) → the
documentation site.

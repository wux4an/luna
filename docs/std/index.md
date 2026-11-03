---
title: The standard library
order: 60
---

# The standard library

The standard library, `@std`, has 60 modules. Each one is loaded with `require("@std.<name>")`, and `std.<name>` works too. The modules are grouped by topic in the pages of this section. Each module is documented with every function, and each example in its documentation is tested.

| Module | What it is for |
|---|---|
| [`@std.archive`] | Read, write and extract `tar` and `zip` archives, without letting a hostile archive escape its directory. |
| [`@std.async`] | Tasks, groups, channels, timeouts and cancellation, over one event loop. |
| [`@std.bench`] | Benchmarks that report the time and the rate of each function. |
| [`@std.bit`] | Bit operations on integers. |
| [`@std.bytes`] | Binary data in strings: build, read and split bytes. |
| [`@std.cc`] | Run luna's C and C++ compilers from a script under `luna run`. |
| [`@std.class`] | Classes with inheritance, and checks of an object's class. |
| [`@std.cli`] | Command-line programs with flags, commands, help and prompts. |
| [`@std.collections`] | Ordered maps, sets, queues, heaps, counters and an LRU cache. |
| [`@std.color`] | Colors and styles for terminal output, with palettes and gradients. |
| [`@std.compress`] | gzip, zlib, deflate, brotli and zstd compression. |
| [`@std.crypto`] | Digests, keys, signatures, encryption and key derivation. |
| [`@std.csv`] | CSV rows and records, with headers. |
| [`@std.datetime`] | Dates, times and time zones from the IANA database. |
| [`@std.dotenv`] | `.env` files of `NAME=value` lines. |
| [`@std.embed`] | Files that `luna build` puts inside a binary. |
| [`@std.encoding`] | Base64, base32, base58, hex, percent and other encodings of bytes. |
| [`@std.env`] | Environment variables, the current directory and the usual directories of a user. |
| [`@std.fmt`] | Format numbers, sizes, tables and plural forms for people. |
| [`@std.fs`] | Read, write, list and watch files and directories. |
| [`@std.hash`] | Fast hashes such as CRC-32, xxHash and FNV, for tables and checksums. |
| [`@std.html`] | Parse HTML as a browser does, and escape text for it. |
| [`@std.http`] | HTTP status codes, errors and headers. |
| [`@std.i18n`] | Translated messages, with the plural forms of each language. |
| [`@std.ini`] | INI files, with their sections and keys. |
| [`@std.int64`] | 64-bit integers, which a Lua number cannot hold exactly. |
| [`@std.iter`] | Iterators over ranges, strings, tables and lists. |
| [`@std.json`] | JSON, with JSON Lines and exact integers. |
| [`@std.log`] | Logs with levels and fields, as text or JSON. |
| [`@std.markdown`] | Markdown as a syntax tree or as HTML, with front matter. |
| [`@std.math`] | Math beyond Lua's math library: clamping, interpolation and integer functions. |
| [`@std.mime`] | The MIME type of a file name, and the file name extensions of a type. |
| [`@std.net`] | TCP and Unix sockets, UDP, DNS and IP addresses. |
| [`@std.password`] | Password hashing with Argon2id, and checks of bcrypt hashes. |
| [`@std.path`] | Join, split and clean paths as text, without touching the disk. |
| [`@std.pattern`] | File-name globs such as `*.lua` and `**`. |
| [`@std.peg`] | Parsers built from rules, with LPeg. |
| [`@std.process`] | Run other programs, read their output and talk to them while they run. |
| [`@std.random`] | Random numbers: a seeded generator for tests and a secure one for secrets. |
| [`@std.regex`] | Regular expressions with PCRE2 and its JIT. |
| [`@std.schema`] | Check that a value has the shape that a description gives. |
| [`@std.semver`] | Semantic versions: parse, compare and match ranges. |
| [`@std.serialize`] | Lua values as Lua source, and back, in a deterministic order. |
| [`@std.shlex`] | Split and join command lines the way a shell reads them. |
| [`@std.signal`] | Handlers for the signals that the system sends a program, such as Ctrl-C. |
| [`@std.sql`] | Tables declared in Lua, queries, relations, transactions and migrations. |
| [`@std.sqlite`] | A SQLite database, with safe defaults. |
| [`@std.tablex`] | Helpers for tables: copy, merge, filter, find and compare. |
| [`@std.template`] | Text and HTML templates, with escaped output. |
| [`@std.test`] | Tests with groups, table-driven cases, snapshots, spies and fake time. |
| [`@std.text`] | Trim, split, pad, wrap and change the case of text. |
| [`@std.time`] | The current time, the monotonic clock, durations and sleep. |
| [`@std.tls`] | TLS connections and servers, with certificates. |
| [`@std.toml`] | TOML documents, as used for configuration. |
| [`@std.tty`] | Terminals: colors, cursor, screen size and keys. |
| [`@std.url`] | URLs as the WHATWG standard parses them, and query strings. |
| [`@std.utf8`] | UTF-8 text: characters, lengths, case, normalization and width. |
| [`@std.uuid`] | UUIDs, ULIDs and time-ordered identifiers. |
| [`@std.xml`] | XML documents: parse, write and find elements. |
| [`@std.yaml`] | YAML documents, with the YAML 1.2 core schema. |

## Which module do I want?

- To read or write a configuration file: [`@std.toml`], [`@std.yaml`], [`@std.json`], [`@std.ini`] or [`@std.dotenv`]. See [Read configuration files](../guides/settings.md).
- To work with files and folders: [`@std.fs`] and [`@std.path`].
- To run another program: [`@std.process`].
- To make a command-line program: [`@std.cli`].
- To serve or call HTTP: [`@std.http.server`] and [`@std.http.client`].
- To store data in a database: [`@std.sqlite`] or [`@std.sql`].
- To hash a password: [`@std.password`]. To encrypt or sign data: [`@std.crypto`].
- To run work at the same time: [`@std.async`].
- To match text: [`@std.regex`] for regular expressions, or [`@std.pattern`] for file names.
- To work with dates and time zones: [`@std.datetime`].
- To write tests: [`@std.test`]. To measure speed: [`@std.bench`].

## See also

- [How-to guides](../guides/index.md): tasks that use several modules together.
- [Reference](../reference/index.md): the flags, the settings and the codes of luna.

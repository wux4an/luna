---
title: Text and bytes
order: 30
---

# Text and bytes

These modules work with the characters and the bytes of a string. A text is a string of UTF-8, and bytes are binary data in a string. Lua 5.1 counts bytes, so the modules here count characters where that matters.

| Module | What it is for |
|---|---|
| [`@std.text`] | Trim, split, pad, wrap and change the case of text. |
| [`@std.fmt`] | Format numbers, sizes, tables and plural forms for people. |
| [`@std.utf8`] | UTF-8 text: characters, lengths, case, normalization and width. |
| [`@std.encoding`] | Base64, base32, base58, hex, percent and other encodings of bytes. |
| [`@std.bytes`] | Binary data: build, read, split and pack bytes. |
| [`@std.bit`] | Bit operations on integers. |
| [`@std.int64`] | 64-bit integers, which a Lua number cannot hold exactly. |
| [`@std.pattern`] | File-name globs such as `*.lua` and `**`. |
| [`@std.regex`] | Regular expressions with PCRE2 and its JIT. |
| [`@std.peg`] | Parsers built from rules, with LPeg. |
| [`@std.shlex`] | Split and join command lines the way a shell reads them. |
| [`@std.template`] | Text and HTML templates, with escaped output. |
| [`@std.url`] | URLs as the WHATWG standard parses them, with query strings. |
| [`@std.mime`] | The MIME type of a file name, and the extensions of a type. |
| [`@std.semver`] | Semantic versions: parse, compare and match ranges. |

## See also

- [Parse text](../guides/parsing.md): choosing between the matching tools.
- [Render text and HTML](../guides/templates.md): templates in practice.

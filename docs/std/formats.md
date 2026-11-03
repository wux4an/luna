---
title: Data formats
order: 20
---

# Data formats

These modules read and write the formats that programs exchange and store. Each one reads a text into Lua values, and writes Lua values back into the text.

| Module | What it is for |
|---|---|
| [`@std.json`] | JSON, with JSON Lines and exact integers. |
| [`@std.toml`] | TOML documents, as used for configuration files. |
| [`@std.yaml`] | YAML documents, with the YAML 1.2 core schema. |
| [`@std.xml`] | XML documents: parse them, write them and find elements. |
| [`@std.ini`] | INI files, with their sections and keys. |
| [`@std.csv`] | CSV rows and records, with a header row. |
| [`@std.dotenv`] | `.env` files of `NAME=value` lines. |
| [`@std.serialize`] | Lua values as Lua source, and back, in a deterministic order. |
| [`@std.schema`] | Check that a value has the shape that a description gives. |
| [`@std.markdown`] | Markdown as a syntax tree or as HTML, with front matter. |
| [`@std.html`] | Parse HTML as a browser does, and escape text for an HTML page. |

Decoding a text that is not valid returns `nil`, a message and a code. Encoding a value that the format cannot hold raises an error. For example, [`json.encode`] refuses `math.huge`, because JSON has no infinity.

## See also

- [Read configuration files](../guides/settings.md): reading TOML, YAML, JSON and `.env` files.
- [Parse text](../guides/parsing.md): reading CSV and Markdown.

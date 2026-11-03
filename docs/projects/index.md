---
title: Build a real program
order: 30
---

# Build a real program

Each project in this section is a complete program. Each one combines several standard modules, tests its code and builds a binary.

1. [A todo command](todo.md) keeps a list in a file. It uses [`@std.cli`], [`@std.fs`] and [`@std.json`], and it has a test for the storage.
2. [A link shortener](shortener.md) is a web server with a database. It uses [`@std.http`] and [`@std.sql`]. Its tests run without a network, and it builds for an arm64 server.
3. [A log digest](digest.md) is a script that reads a web access log and writes a report. It uses [`@std.regex`], [`@std.datetime`], [`@std.csv`] and [`@std.template`], and it needs no project.

Finish [Your first project](../start/project.md) first. The projects use `luna init`, `luna run`, `luna test` and `luna build` without explanation.

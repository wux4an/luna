---
title: How-to guides
order: 40
---

# How-to guides

Each guide answers one question. Find the goal you have, and read its guide. The examples that run are tested, so they show what luna does today.

## Tooling

- [Try code in the REPL](repl.md): type Lua and see its results, and run code without a file.
- [Use luna inside LÖVE, Cuberite and other engines](bridge.md): reach `@std` from the Lua of an engine, with `luna bridge`.
- [Restart on every save](watch.md): run a script or the tests again when a file changes.
- [Organize and filter tests](tests.md): name the files, group the tests and run some of them.
- [Benchmark code](bench.md): measure how long a function takes.
- [See how the modules fit](graph.md): a tree, a picture or a size map of the program's modules, with `luna graph`.
- [Configure the linter](lint.md): find problems, change their levels and fix them.
- [Format code](format.md): keep the layout of the code the same in every file.
- [Document your code](document.md): write doc comments and build the site.
- [Configure a project](config.md): set the entry, the output, the targets and the tests in `Luna.toml`.
- [Run the jobs of a project](project-tasks.md): name jobs in `Luna.toml` and run them with `luna task`.
- [Use libraries from others](dependencies.md): add git libraries with `luna add`, and keep them true with `luna tidy`.

## Building

- [Build for another CPU](cross.md): make a binary for another target.
- [Make a binary smaller](size.md): choose the optimization and keep the binary small.
- [Ship files inside the binary](embed.md): embed the files that the program reads.
- [Compile C with luna cc](native.md): build C programs with the compiler inside luna.
- [Run code before the build](build-script.md): generate modules, compile C and download sources with `build.lua`.

## Programs

- [Read, write and watch files](files.md): work with files, directories and paths.
- [Read configuration files](settings.md): read TOML, YAML, JSON, `.env` and environment variables.
- [Write a command-line app](commands.md): parse flags, arguments and subcommands.
- [Serve HTTP](server.md): routes, middleware and responses.
- [Call an HTTP API](client.md): send requests and read the responses.
- [Use a database](database.md): SQLite, transactions and migrations.
- [Run things at the same time](tasks.md): tasks, groups, channels and timeouts.
- [Run other programs](processes.md): start processes and read their output.
- [Parse text](parsing.md): patterns, regular expressions, parsers and CSV.
- [Work with dates and time zones](dates.md): parse, format and convert times.
- [Hash passwords and encrypt data](secrets.md): passwords, hashes, keys and random values.
- [Translate a program](translate.md): messages in several languages, with plurals.
- [Render text and HTML](templates.md): templates with values, and HTML that is safe to write.

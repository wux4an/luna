---
title: Document your code
order: 60
---

# Document your code

`luna doc` builds a documentation site from the comments of your Lua code. A comment above a function documents that function, and each example in a comment runs as a test. This guide shows how to write the comments, check the examples and publish the site.

## Write a doc comment

A doc comment starts with `---` and sits right above the function or the table it describes. Its first sentence is the summary that appears in lists. The `---@param` and `---@return` lines give the types of the values. An example is a `lua` block inside the comment:

```lua no-run
local greet = {}

--- A greeting for `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
  return ("Hello, %s!"):format(name)
end

return greet
```

The example in the comment is a test. It shows the value that the function returns, and `luna test` checks it.

## Read one name in the terminal

Give `luna doc` a name to print its documentation in the terminal. For `greet.hello`, it prints the signature of the function, its summary, and its parameters and return values:

```sh
luna doc greet.hello
```

A name is looked up in the modules of the project, and then in `@std`. The names of `@std` are written with the prefix, as in code: `luna doc @std.fs.read`. A name needs a project, a `Luna.toml` in the directory or above it. Outside a project, `luna doc greet.hello` stops at once with the error `E0715`. The names of `@std` work anywhere.

## Document files

Give `luna doc` the path of one or more Lua files to document those files, in a project or not:

```sh
luna doc ./hello.lua
luna doc a.lua b.lua
```

The terminal shows each module of the files with every item in full. An argument is a file when it is a file that exists, or when it ends in `.lua`. A `.lua` file that does not exist is the error `E0716`. Files and a name together are the error `E0717`.

The other options work on the files too. `-o dir` and `--serve` make a site of only those files. `--check` runs their examples and checks their docs. `--coverage` and `--format` use only those files.

```sh
luna doc ./hello.lua -o site
luna doc ./hello.lua --check
```

## Read the docs of luna and @std

`luna doc @std` lists the modules of the standard library in the terminal, each with its summary, and `luna doc @std.fs.read` shows one name. Both work anywhere. `@std` never writes a site: `-o` and `--serve` with it stop with the error `E0718`. `--format md|json`, `--check` and `--coverage` work with `@std`; `--format` writes to the standard output.

To read all of luna's documentation, its guides and the reference of `@std`, as a site, run:

```sh
luna --tour
```

It serves the site that luna's build installed next to the binary on `localhost`, from port 4242 (or the next free one), until you press Ctrl-C.

A project's site links the names of `@std` only when `[doc] std_url` says where its reference is; without it they are plain code.

## Check the examples

`luna doc --check` runs the examples of the docs, as `luna test` does. It writes nothing. A failing example is an error, with the code `L8002`:

```sh
luna doc --check
```

```text
src/greet.lua (0.08 s)
  ✓ doc: greet.hello (block 1)

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Find the names without docs

`luna doc --coverage` shows the share of each module that has docs and examples:

```sh
luna doc --coverage
```

```text
module  documented  with examples
greet   1/2  50%    1/1 100%
messy   0/1   0%    —
typo    0/1   0%    —
total   1/4  25%    1/1 100%
```

The `doc` lints check the comments as well. For example, `broken-doc-link` reports a link to a name that does not exist. See [Error and lint codes](../reference/codes.md).

## Build the site

Run `luna doc` without a name. It writes the site to `dist/doc`, which is the `output` of `[doc]`:

```sh
luna doc
```

```text
luna doc: 32 page(s) in dist/doc
```

Open `dist/doc/index.html` in a browser. The site is a folder of static files. Copy the folder to any web server to publish it.

To see changes while you edit, run `luna doc --serve`. It serves the site on `localhost`, rebuilds it on each change and reloads the browser.

## Add guides

Each Markdown file in `docs` is a page of the site. A guide starts with front matter that gives its title and its place in the sidebar:

```md
---
title: Your first project
order: 30
---
```

The directory `docs` is the default. Set `guides` in `[doc]` to use another directory. To link an item of the code, put its name in brackets and code font, as in ``[`greet.hello`]``.

## Translate the guides

Write a translation as a Markdown file next to the original. Add the language to the name, before `.md`: `docs/start/hello.md` in Spanish is `docs/start/hello.es.md`, and the home `docs/index.md` is `docs/index.es.md`. Nothing is configured.

```text
docs/
  index.md
  index.es.md
  start/
    hello.md
    hello.es.md
```

The languages are the values that `language` takes in `[doc]`: `en`, `es`, `pt`, `fr`, `it`, `ro` and `ca`. A name such as `v1.2.md` is an ordinary guide, because `2` is not a language.

`luna doc` builds the site once for each language it finds. The language of the guides (`language`, `en` by default) is at the root of the site. Each other language is in a directory of its own: `es/index.html`, `es/guide.start.hello.html`, `es/std.fs.html`. In each language:

- The text of the site (Search, Parameters, Returns) is in that language.
- A guide is its translation when there is one. Otherwise it is the original, with a note that says it is not translated yet.
- The pages of modules and types are the same. Doc comments are not translated.
- Each guide has the title and the `order` of its own front matter.
- A link to another guide, such as `[next](next.md)`, goes to the page of the same language.
- The search, the index and the Markdown copies are the ones of that language.

When the site has more than one language, the top bar has a menu to change the language. Each entry is a link to the same page.

A translation is a guide, and its code may differ from the original's. `luna test` and `luna doc --check` run its examples as tests of their own, and check its `no-run` blocks.

A translation needs its original. If `docs/start/hello.md` does not exist, `docs/start/hello.es.md` is an error, `E0714`, that names the file. A translation into the language of the guides is an error too.

## Set the site's settings

The `[doc]` table of `Luna.toml` sets the title, the logo, the accent color and the links to source files. See [Luna.toml](../reference/toml.md).

## Change the colors

Set the colors of the site in `[doc.theme]`, and the colors of its dark theme in `[doc.theme.dark]`. Every name is optional:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
keyword = "#bd93f9"
```

Build the site again to see them. Every name the theme takes is in [`[doc.theme]`](../reference/toml.md#doctheme).

## What can go wrong

- A failing example stops `luna doc --check` with exit code `1`. Read the message: it names the line of the comment.
- A translation without its original stops `luna doc`, `luna doc --check` and `luna test` with `E0714`. Write the original, or rename the file.
- A private name, such as `_helper` or one marked `---@private`, is left out of the site. Use `--private` to include it.

## See also

- [Organize and filter tests](tests.md): the tests that `luna test` runs, with the examples.
- [Configure a project](config.md): the `[doc]` settings in `Luna.toml`.

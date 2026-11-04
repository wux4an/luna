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
- A private name, such as `_helper` or one marked `---@private`, is left out of the site. Use `--private` to include it.

## See also

- [Organize and filter tests](tests.md): the tests that `luna test` runs, with the examples.
- [Configure a project](config.md): the `[doc]` settings in `Luna.toml`.

---
title: Render text and HTML
order: 240
---

# Render text and HTML

[`@std.template`] fills a text with data. A template is a string with `<% %>` tags that hold Lua code. Its output tag, `<%= %>`, escapes the value for HTML, so a user's text cannot add a tag to the page. [`@std.html`] parses and escapes HTML for the cases that a template does not cover.

## Fill a template with data

[`template.render`] compiles a template and fills it with a table of data. A `<%= %>` tag writes the value of its expression:

```lua
local template = require("@std.template")

template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
```

## Escape values for HTML

`<%= %>` escapes the characters `&`, `<`, `>`, `"` and `'`. A value that holds markup is written as text, not as a tag:

```lua
local template = require("@std.template")

template.render("<p><%= text %></p>", { text = "<b>bold</b>" }) --> "<p>&lt;b&gt;bold&lt;/b&gt;</p>"
```

Use `<%- %>` only for a value that you have checked yourself. It writes the value without escaping.

## Repeat a part of a template

Code in `<% %>` runs in the template. A loop repeats the text between its tags:

```lua
local template = require("@std.template")

local page = template.render(
  "<ul><% for _, name in ipairs(names) do %><li><%= name %></li><% end %></ul>",
  { names = { "Ana", "Bo" } }
)
page --> "<ul><li>Ana</li><li>Bo</li></ul>"
```

## Compile a template once

A program that renders the same template many times compiles it once. [`template.compile`] returns a function that takes the data and returns the text:

```lua
local template = require("@std.template")

local item = template.compile("<li><%= item %></li>")
item({ item = "Tea" }) --> "<li>Tea</li>"
item({ item = "Milk" }) --> "<li>Milk</li>"
```

## Read a template from a file

[`template.compile_file`] reads a template with [`@std.fs`]. A template can name another template with `include`, and the names are relative to the file. Keep the templates in a directory, and embed them with [`@std.embed`] when the program ships as a binary.

## Parse HTML

[`html.parse`] reads an HTML document, and it never fails: it fixes the tags that are not closed in the right order, as a browser does. [`html.escape`] escapes text for an HTML page, and [`html.unescape`] turns the entities of HTML back into characters:

```lua
local html = require("@std.html")

html.escape("Tom & Jerry <3") --> "Tom &amp; Jerry &lt;3"
html.unescape("Tom &amp; Jerry") --> "Tom & Jerry"
```

## What can go wrong

- A template with a tag that is not closed gives `nil`, a message and a code. Read the message: it names the line of the template.
- A `<%- %>` tag with user text lets that text write markup into the page. Use `<%= %>` for user text.
- A value that the template does not have is `nil`, and `<%= %>` writes an empty string for it. Check the data before you render.

## See also

- [Translate a program](translate.md): translated text in templates.
- [Serve HTTP](server.md): sending the rendered page as the answer of a route.

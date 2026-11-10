# Writing luna's documentation

The rules every page of luna's documentation follows: the reference in
@std's `---` comments, and the guides in `docs/`. They come from
research on the best documentation there is (sources at the end) and
from what luna doc can do. Follow them exactly; when in doubt, copy the
gold examples below.

The goal: a reader who has never seen luna writes, tests and ships a
program in five minutes, and finds any answer in one search.

## 1. Four kinds of page, never mixed

Every page is one of four kinds (Diátaxis). Mixing them is the most
common failure of documentation.

| Kind | The reader wants to | Where | Title reads like |
|---|---|---|---|
| Tutorial | learn, by doing | `docs/start/`, `docs/tour/`, `docs/projects/` | "Your first project" |
| How-to | reach a goal they already have | `docs/guides/`, `docs/cookbook/` | "Call an HTTP API" |
| Reference | look up a fact | @std's `---` comments, `docs/reference/` | `fs.read`, "Luna.toml" |
| Explanation | understand why | `docs/concepts/`, `docs/curiosities/` | "The error convention" |

A tutorial that stops to explain history, a reference entry that gives
advice, a how-to that teaches the basics: all wrong. Link instead.

## 2. Voice and words

- Write to **you**. Never "we", "the user" or "one". Say "luna" for the
  project.
- Active voice, present tense. Steps are imperative: "Run `luna test`."
- Plain, literal English for readers who are not native speakers and
  for machines: one idea per sentence, 15 to 20 words, 30 at most.
  Paragraphs of 1 to 4 sentences, the point first.
- Put the condition before the instruction: "If the file is missing,
  create it."
- Never write: "simply", "just", "easy", "easily", "obviously", "of
  course", "please", "note that", "currently", "new", "basically",
  "powerful", "blazing", "seamless", "robust", "e.g.", "i.e.", "etc.".
  Write "for example" and "that is", or delete.
- No contractions in reference text; guides may use them sparingly.
- American spelling, serial comma, sentence-case headings.
- Numbers with units are digits: "64 KiB", "30 seconds". Dates are ISO
  8601: `2026-11-02`.
- Never say what may happen when you know what happens. "Can" is
  ability, "might" is possibility.

### One word per thing

| Say | Never |
|---|---|
| module (`@std.fs`) | library, package |
| function; method (called with `:`) | routine, procedure |
| table; array (a sequence table) | dictionary, map, object, hash |
| string; text (a string meant as UTF-8 prose); bytes (binary data in a string) | buffer |
| path (a string); file (an open handle) | filename, descriptor |
| the error convention: `nil, message, code` | the error triple, error tuple |
| script (run by `luna run`); program (any code); binary (made by `luna build`) | executable, exe |
| project (has a `Luna.toml`); target (`linux/arm64`) | workspace, platform |
| raise (an error is raised) | throw, panic |

Identifiers are in code font, exactly as written: `fs.read`, `opts`,
`--watch`. A module's first mention on a page is its full name
`@std.fs`; then `fs`.

## 3. The reference: an item's `---` comment

The comment right above a definition documents it. Its parts, always in
this order:

1. **Summary.** One sentence on the first line, at most 90 characters,
   ending with a period. It must make sense alone in a list or a search
   result.
   - Functions and methods start with a third-person verb: "Reads",
     "Returns", "Creates", "Opens", "Waits". Predicates: "Returns `true`
     if ...".
   - Types: a noun phrase: "A connection to one database file."
   - Values: a noun phrase with its unit: "Largest header block, in
     bytes."
   - Never repeat the name, never "This function", "Used to", "Helper".
2. **What to know.** An optional paragraph (at most 5 lines) with what a
   caller cannot guess from the signature: a default, ownership, whether
   it waits, what an edge input does. No algorithm, no internals.
3. **`# Examples`.** Always, for every public function, method, type and
   module. Plural even with one example. See section 5.
4. **`# Errors`.** For any function that can return `nil, message,
   code`. See section 6.
5. **`# Raises`.** Programming errors only: "Raises if `path` is not a
   string."
6. **`# Notes`.** Bullets, one sentence each, in this order: waiting
   (does it yield inside tasks?), threads, platform, who closes what,
   limits ("Stops at 64 MiB and returns `limit`.").
7. **Annotations**, last, right above the code (nothing between them and
   the definition, not even a blank line): `---@param`, `---@return`,
   `---@see`, `---@since`, `---@keyword`, `---@deprecated`.

### Parameters and returns

- `---@param name type text`: the text says meaning, unit, default and
  allowed values, in lower case, without a final period. Never restate
  the type ("a string").
- Optional parameters (`name?`) say their default: "seconds to wait;
  waits forever when nil".
- An options table is a `---@class` with one `---@field` per option,
  each with its default. Never describe options only in prose.
- Every `---@return` has a name and text. For the error convention:

  ```lua
  ---@return string? contents the whole file
  ---@return string? message why it failed
  ---@return string? code a stable code (see Errors)
  ```

- Closed sets of strings are a `---@alias` whose every `---| value`
  line has a `# text` in the same grammatical form.

### Links

- The first mention of another item in a comment is a link:
  `` [`fs.write`] ``, `` [`@std.path`] ``. Later mentions are plain code.
- `---@see` names the 1 to 3 items a reader wants next: the opposite
  operation (read/write, encode/decode, open/close), the streaming
  variant, the higher-level helper.
- `---@keyword` lists up to 6 names other languages use for the same
  thing, so search finds it: `readFile`, `slurp`, `cat`.

## 4. The reference: a module's top comment

The first comment of the file (its `--` lines before any code) is the
module's page. It is **for users only**: what the module is for, never
how it is built. Developer notes (mixed module, native core, spec
paths) go after a blank line, as ordinary comments below it.

```lua
-- Reads, writes, lists and watches files and directories.
--
-- Every function that can fail returns `nil, message, code` and raises
-- only for wrong arguments. Paths are strings; [`@std.path`] joins and
-- splits them. With [`@std.async`] loaded, calls that wait let other
-- tasks run.
--
-- # Examples
--
-- ```lua
-- local fs = require("@std.fs")
-- assert(fs.write("notes.txt", "buy milk\n"))
-- fs.read("notes.txt") --> "buy milk\n"
-- ```
--
-- # Topics
--
-- ## Reading and writing
-- - [`read`]
-- - [`write`]
-- - [`append`]
--
-- ## Directories
-- - [`list`]
-- - [`mkdir`]
-- - [`walk`]

-- (Developer notes, after a blank line: a mixed module over
-- @std.fs.native; internals/specs/std-fs.md.)
local core = require("@std.fs.native")
```

- Summary: a verb phrase naming what the module does.
- One or two short paragraphs: the model of use, the error convention,
  how it waits, limits.
- One tour example (5 to 12 lines) showing the most common workflow.
- `# Topics`: 3 to 8 groups named by task, in the order a reader needs
  them; every public item in one group.
- Mention related modules with links. Standards (RFCs) as Markdown links.

## 5. Examples: the most important part

Examples run. Every ```` ```lua ```` block is a test (`luna test`,
`luna doc --check`), so an example that lies fails the build.

1. **The first example is the smallest realistic success,** with its
   result shown by `-->`: `fs.read("notes.txt") --> "buy milk\n"`.
   1 to 6 visible lines. Any example is at most 15 visible lines; longer
   ones go to a file named by `---@example`.
2. **Show the result, not only the call.** Prefer `expr --> value` (it is
   checked) to `print`. Use `print(x) --> text` only when printing is the
   point.
3. **Hide the setup** with `# ` lines: a `require` the reader does not
   need to see, a temporary file, a table of test data. The block still
   runs them.

   ```lua
   --- ```lua
   --- # assert(fs.write("config.toml", 'port = 8080\n'))
   --- local config = assert(toml.decode(fs.read("config.toml")))
   --- config.port --> 8080
   --- ```
   ```

   The module's own local comes by itself: a block in `@std.fs`'s docs
   has `fs` (`local fs = require("@std.fs")` is implied).
4. **Real names and values.** `config.toml`, `"ada@example.com"`, port
   `8080`, `example.com`, `192.0.2.1`. Never `foo`, `bar`, `x`, `test123`.
   Secrets are visibly fake: `"not-a-real-key"`.
5. **Handle failure the way readers should copy it.** Wrap a call that
   can fail in `assert(...)` in a script-like example, or check `nil,
   message, code`. Never drop the error silently.
6. **One idea per example.** Later examples (at most 3 per item) each
   show one more behavior: an option, the failure path, the iterator
   form. Each has a one-line lead-in sentence above it: "With a
   timeout:". Never a heading like "A simple example".
7. **Deterministic.** Pin time, randomness and ports: `random.new(42)`,
   fixed dates, loopback only. A value that changes from run to run is
   shown with an ellipsis: `uuid.v4() --> "3f8e2a9c-…" (… random)`.
8. **Files.** Each example runs in an empty temporary directory: write
   what you read, with hidden lines. Never touch `/etc`, `$HOME` or the
   network.
9. **Kinds of block:**
   - plain ```` ```lua ```` (runs): 90 % of examples;
   - ```` ```lua no-run ````: checked by LuaLS, never run. For the
     network, servers, signals, terminals, sleeps, host programs and
     destructive calls. Declare what it assumes on hidden lines:
     `# local conn ---@type std.net.conn`;
   - ```` ```lua should-raise ````: in `# Raises`, a block that must raise;
   - ```` ```lua ignore ````: only for text that is not Lua (a table field,
     part of a chain). Avoid it; say why in the sentence before.
10. **Checks:** `--> value` (a Lua literal, compared deeply), `--> error:
    text` (the call raises with `text`), `--> error: start...` (the
    message starts so), `--> ...` (only runs). Prose after a value is not
    checked: `--> 1 (the first match)`.
11. **luna fmt style** inside examples: 2 spaces, double quotes.

## 6. Errors

luna's error convention: a function that can fail returns `nil, message,
code`; `code` is a stable string. A wrong argument (a programming error)
raises.

```lua
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `path` does not exist.
--- - `permission`: the file exists but cannot be read.
---
--- ```lua
--- local text, err, code = fs.read("missing.txt")
--- code --> "not_found"
--- ```
```

- Write "Returns `nil, message, code`:" once, then one bullet per code:
  "`code`: when it happens." Most likely first.
- Only codes the function can return. No `# Errors` for a function that
  cannot fail.
- One example of the failure path, checked with `-->`.
- Quote an error message exactly when you quote it, so it can be
  searched.

## 7. Guides (`docs/`)

- Front matter: `title` and `order` (steps of 10). One `# Title` heading
  at the top, the same as `title`.
- A section is a directory with an `index.md`: the section's purpose and
  its pages in reading order.
- Every ```` ```lua ```` block runs (as in the reference); a tutorial's
  blocks together are the whole program. Shell commands are
  ```` ```sh ````, their output ```` ```text ````, taken from a real run.
- Link the API, never paste signatures: `` [`http.server.app`] ``.
- End every page with "Next:" and one link (tutorials), or "See also"
  with 1 to 3 links (how-tos, concepts).

### Tutorial

Show the destination first ("By the end you have a binary that ...").
Every step makes visible output, shown right after it. One path: no
alternatives, no flags the step does not need. Explanation in one or two
sentences, then a link to a concept page. One planned mistake, with its
error code and `luna --explain`, teaches more than any warning.

### How-to

The title is the goal in the reader's words: "Call an HTTP API", not
"Using @std.http.client". One sentence of context, then the shortest
complete working answer, then variations. Say what can go wrong (the
codes the reader sees). Link the reference for every option.

### Explanation

Answers "why is it like this?": the decision, the alternatives not
taken, the cost. Short illustrative code (it still runs). No steps.

### Cookbook recipe

A problem as the title ("Retry with backoff"), the code (10 to 30 lines,
it runs), its output, two sentences of why. Nothing else.

## Translations

Every page in `docs/` has a translation beside it (`name.<lang>.md`, for es, pt, fr, it, ro and
ca). They follow [`translating.md`](translating.md): its terms, and the rules on code and links.

## 8. Headings, lists, notes

- Headings are sentence case, descriptive and unique on their page (they
  are anchors, search entries and chunks for AI readers): "Read a file
  line by line", never "Usage" or "Overview".
- Do not skip levels. Reference comments use the fixed sections only.
- Numbered lists are steps, bullets are not ordered, tables hold items
  with two or more attributes. Items of a list share one grammatical
  form. At most about 7 items; more become a table or groups.
- Notes are rare and short (1 to 3 sentences). A warning goes before the
  step it is about and says the consequence, then the action.
- Link text names the destination; never "here" or a bare URL.

## 9. For AI readers too

Assistants read chunks. Each section stands alone: it names the module
and the function in full. State what does not exist when a reader from
another language would guess it: "`fs` has no `exists`: use `fs.stat`."
Examples are copied verbatim, so they must be correct and idiomatic.

## 10. Before you finish a page

- [ ] Summary: one sentence, a verb (or a noun phrase for types), under
      90 characters, a period.
- [ ] Every public item has an example; `luna doc @std --check` passes.
- [ ] Every parameter, return, option and alias value has text.
- [ ] `# Errors` lists exactly the codes the function returns.
- [ ] No forbidden word (section 2); one word per thing.
- [ ] The first mention of another item is a link; `luna lint` has no
      `broken-doc-link`.
- [ ] Only comments changed in `src/std`: never code.

## Sources

- Diátaxis: https://diataxis.fr
- Rust RFC 1574 (API documentation conventions): https://rust-lang.github.io/rfcs/1574-more-api-documentation-conventions.html
- Rust API Guidelines, documentation: https://rust-lang.github.io/api-guidelines/documentation.html
- rustdoc: https://doc.rust-lang.org/rustdoc/how-to-write-documentation.html
- Go doc comments: https://go.dev/doc/comment
- Elixir, writing documentation: https://hexdocs.pm/elixir/writing-documentation.html
- MDN, API reference pages: https://developer.mozilla.org/en-US/docs/MDN/Writing_guidelines/Page_structures/Page_types/API_reference_page_template
- Google developer documentation style guide: https://developers.google.com/style/highlights
- Kubernetes documentation style guide: https://kubernetes.io/docs/contribute/style/style-guide/
- Python devguide style guide: https://devguide.python.org/documentation/style-guide/
- JSR, writing docs and scoring: https://jsr.io/docs/writing-docs
- Deno, getting started: https://docs.deno.com/runtime/
- Bun docs: https://bun.sh/docs
- Go, getting started: https://go.dev/doc/tutorial/getting-started
- The Rust Book: https://doc.rust-lang.org/book/
- Django documentation contents: https://docs.djangoproject.com/en/stable/contents/
- Nielsen Norman Group, progressive disclosure: https://www.nngroup.com/articles/progressive-disclosure/
- llms.txt: https://llmstxt.org

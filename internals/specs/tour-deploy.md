# Spec: the tour as a website (a deploy profile)

Status: **done** (2026-12-06). read.txt point 5: the user will host luna's documentation site on Netlify,
and it weighs too much because of the languages.

## The problem, measured

`lib/luna/docs` (the tour, built by `scripts/tour.lua`, stored brotli-compressed) is 34 MB. Each of the six
translations (`ca`, `es`, `fr`, `it`, `pt`, `ro`) is about 4 MB, and most of it is a copy of @std's reference
pages. Their content is English in every language (the docs are written in English, luna-doc.md decision
48); only the interface around them is translated: menus, labels, search, headings luna adds. Uncompressed
(`--plain`, what a static host serves), the copies cost several times more.

## The profile: `luna run scripts/tour.lua <dir> --deploy`

A site for a static host (Netlify, GitHub Pages), plain files with every link relative, as `--plain`, but:

- **Reference pages are written once.**
  - The @std reference and `source/` pages exist only in English.
  - Their interface strings carry `data-i18n` keys.
  - A small script (`_luna/i18n.js`) loads the reader's catalog (`_luna/i18n/<lang>.js`, the `labels` luna
    doc already translates) and replaces those strings.
  - The language comes from the switcher, kept in `localStorage`, else `navigator.languages`, else
    English.
  - Without JavaScript the pages read in English.
- **Guides stay translated pages.** Guides are real translated text (`name.<lang>.md`), so `<lang>/`
  keeps only them.
  - A guide links to the reference pages at their one English path.
  - The switcher on a reference page keeps the reader on that page and changes the interface language.
  - The switcher on a guide moves to the guide's translation.
- **The search index** is shared: one index of names (language-neutral) plus each language's guide
  entries, loaded on demand.
- **Built once.** Assets (fonts, CSS, the inventory) are written once at the root, never per language.
- **`netlify.toml`.** The profile writes one with:
  - long cache headers for `_luna/` assets;
  - `Content-Type` for `.md` and `llms*.txt`;
  - no redirects needed, because every link is relative.
- `luna --tour` (local, brotli files) is unchanged; the profile is another output of the same build
  (`site.build` gets a `deploy` option next to `share`).

## Goal

Less than a third of today's plain size for the whole site. Measure before and after, and record the
numbers in this spec.

## Testing strategy

- **Every page is reachable:** a link checker over the built tree finds no relative link that misses.
- **The switcher, on one reference page and one guide:**
  - on the reference page, the `data-i18n` keys resolve in all six catalogs;
  - on the guide, it reaches the translated page.
- **No JavaScript:** the pages are complete in English.
- **Size:** a test fails if the deployed tree grows past the recorded budget by more than 10 %.
- Only tests/doc's tour tests run while working on it (test selection).

## Boundaries

- Ask first: anything Netlify-specific beyond `netlify.toml` (functions, edge redirects).
- Never: a build step that needs Node or another host tool. Plain files written by luna.

## Decisions and measured numbers

Measured on 2026-12-06 with the tree of this commit:

| Profile | Bytes | Files |
|---|---|---|
| `--plain` (before) | 133,263,690 | 4,785 |
| `--deploy` (after) | 42,947,779 | 1,723 |

The deployed tree is 32.2 % of the plain one (goal: under a third, 44.4 MB). `tests/doc/deploy_test.lua`
holds the recorded size and fails past +10 %; update it with the spec when the documentation grows on purpose.

1. **How to deploy.** `luna run scripts/tour.lua <dir> --deploy` (in luna's tree, with luna built), then give
   Netlify the directory `<dir>` as it is (drag and drop, `netlify deploy --dir <dir> --prod`, or a repository
   whose publish directory it is). The directory holds `_headers` (read by Netlify from the published
   directory in every kind of deploy) and `netlify.toml` (the same headers, for a deploy from a repository:
   `publish = "."`). No redirects, no functions. No Node, no other tool.
2. **`site.build` gets `deploy`** next to `share` (`deploy` implies `share`). `luna.cmd.tour.build` passes
   it with `--deploy`; the output is plain files (no compression, as `--plain`). `luna --tour` is unchanged.
3. **What a translation holds:** its home and its guides (and their `search/guides-<lang>.js`). Everything
   else it links to is the root's (`../std.fs.html`, `../all.html`, `../search.html`, `../llms.txt`). A guide a
   language does not translate is not written there: its links go to the root's English page. Translations
   have no Markdown (the Markdown is for programs, and `llms*.txt` are English), no `all.html`, no sources.
4. **Keys.** In the default language the interface's strings carry `data-i18n="<key>"`, or
   `data-i18n-attr="attr=key …"` for attributes. The keys are the names of `labels` (`skip`, `parameter`…)
   and of a few texts with a value (`since`, `see_also`, `extends`, `errors_codes`…), whose values are
   elements marked `data-i18n-arg="name"` that the script moves into the translated template. The catalogs
   (`_luna/i18n/<lang>.js`, English too) are built from `labels`, those texts and the guides' titles
   (`g.<page>`, `s.<section>`, `g.index.html`): the sidebar's titles and the links to the guides follow the
   language (the sidebar's guide links carry no key: the script reads the title by the link's target).
5. **The script (`_luna/i18n.js`).** Language: `localStorage` (`luna-doc-lang`), else `navigator.languages`
   (primary subtag), else English. A reference page (its switcher is marked `data-stay`) changes the
   language and stays; a guide's switcher is a link to the translation, and the click keeps the choice. A
   translated page keeps its own language. A reader without JavaScript reads English; the switcher's links
   lead to each language's home. It does not redirect on load (a back button would loop).
6. **Search.** `_luna/search/index.js` has the names (no guide) and its word files; each language's guides
   are `_luna/search/guides-<lang>.js` (entries, their words, the kinds' names in that language), appended
   by `site.js` for the reader's language (`window.lunaLang`, set by `i18n.js`).
7. **Cache.** `_luna/` has long, immutable cache headers, so the pages name their assets with
   `?v=<hash of the assets>` (the scripts reuse their own query for what they load); a rebuilt asset has
   another URL. Fonts are not part of the hash (their names do not change).
8. **What made it small** (plain to deploy): the reference once instead of seven times (the largest saving),
   no `llms*.txt` or Markdown per language, translations without the modules in the sidebar (the header's
   Index lists them), and a source page's line numbers drawn by CSS counters (a link per line was a third of
   its weight). The sidebar still repeats in every page: it is the next place to look.
9. **Tests.** `tests/doc/deploy_test.lua`: tree shape, every relative link (about 10,000), pages complete
   in English with no script, keys in all seven catalogs (and the placeholders of the templates), switcher
   markup, search files, Netlify files, size. The browser script has no test of its own (no JavaScript
   engine in the repository): check it by hand in a browser after changing it.

10. **Fonts are versioned too** (this replaces the last sentence of decision 7). The stylesheet names each font
    `url(fonts/x.woff2?v=<hash of every font>)`, so a font that changes has another URL and the stylesheet, which the pages
    version, changes with it: `_luna/*` is immutable in full.
11. **Catalogs are read by own properties** (`Object.prototype.hasOwnProperty`, null-prototype tables for what
    the script builds): a key named `constructor` or `__proto__` in a page, an attribute or a catalog is not a text.
12. **The search follows the language.** The guides' entries are chosen after the words are loaded, right before the
    search; and a switch of language (`luna-i18n`) searches again what is shown (the popup, the search page).
13. **Root pages.** The English root pages that are guides (and the home) are English documents: their switcher is a link to the
    translation (the click keeps the choice and leaves), and with another language preferred the script translates only the
    interface around them (menus, labels, the sidebar and the links to the guides); the body stays English until the reader
    follows the switcher. The reference pages (`data-stay`) change language in place. This is what the spec of the profile
    said for each kind of page; the root guides' mixed state is intended, not a bug.

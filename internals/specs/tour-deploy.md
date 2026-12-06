# Spec: the tour as a website (a deploy profile)

Status: **draft** (2026-12-06). read.txt point 5: the user will host luna's documentation site on Netlify,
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

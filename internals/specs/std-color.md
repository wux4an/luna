# Spec: `@std.color`

Status: **implemented**. Asked for by the user before rebuilding luna's command
line on `@std.cli` (2026-10-06): the reference is the Go prototype's
output (sections in bold colors, commands in bright blue, descriptions in
italic gray, colors adapted to the terminal's background).

## Objective

Everything about colors in one module, so terminal programs look good
with little code: color values and their math, styles defined once and
used everywhere, themes, colors that adapt to a light or dark terminal,
gradients — always rendered for the depth the terminal supports, and not
at all when colors are off (`@std.tty`'s policy).

## API

```lua
local color = require("@std.color")

-- Values
local c = color.parse("#ff8700")            -- also "rgb(255, 135, 0)", "hsl(32, 100%, 50%)", 208, "orange"
print(c:hex(), c:rgb())                     --> #ff8700  255 135 0
print(c:lighten(0.2):hex(), c:mix("#0000ff", 0.5):hex(), c:rotate(180):hex())
print(color.contrast("#ffffff", "#767676")) --> 4.54…   (WCAG)
print(c:is_dark(), c:ansi256(), c:ansi16())

-- Styles: made once, used as functions
local heading = color.style({fg = "cyan", bold = true})
local muted = color.style({fg = 245, italic = true})
print(heading("Usage:") .. " luna <command>")
local warning = heading:with({fg = "yellow"})

-- Colors that follow the terminal's background
local accent = color.adaptive({light = "#005f87", dark = "#5fd7ff"})
local link = color.style({fg = accent, underline = true})

-- Themes: named styles
local theme = color.theme({heading = {fg = "cyan", bold = true}, muted = {fg = 245, italic = true}})
print(theme.heading("Commands:"), theme.muted("…"))

-- Gradients
print(color.gradient("Luna", {"#7f5af0", "#2cb67d"}))
```

| Function | Result |
|---|---|
| `color.parse(value)` | A color from `#rgb`/`#rrggbb`, `rgb(r, g, b)`, `hsl(h, s%, l%)`, a 0–255 terminal index, a terminal color name or a CSS color name; or `nil, message, "invalid"` |
| `color.rgb(r, g, b)`, `color.hsl(h, s, l)` | A color from its components (0–255; degrees and 0–1) |
| `c:hex()`, `c:rgb()`, `c:hsl()` | Its forms |
| `c:lighten(t)`, `c:darken(t)`, `c:saturate(t)`, `c:desaturate(t)`, `c:rotate(degrees)`, `c:mix(other, t)`, `c:invert()`, `c:grayscale()` | New colors |
| `c:luminance()`, `c:is_dark()`, `color.contrast(a, b)` | Relative luminance, and the WCAG contrast ratio (1–21) |
| `c:ansi256()`, `c:ansi16()` | The nearest terminal palette index |
| `color.paint(text, spec, depth?)` | `text` in a style for a depth (default: stdout's) |
| `color.style(spec)` | A style: called with text it paints it; `:with(spec)`, `:render(text, depth)`, `:sgr(depth)` |
| `color.adaptive({light, dark})` | A color chosen by the terminal's background (`tty.background()`) |
| `color.theme({name = spec, …})` | A table of styles |
| `color.gradient(text, colors, depth?)` | Each character colored along the colors |

A style spec: `fg`, `bg` (a terminal color name such as `"red"` or
`"bright_blue"`, which follows the user's terminal theme; any value
`color.parse` takes; a color; an adaptive color), `bold`, `dim`,
`italic`, `underline`, `inverse`, `strike`.

`@std.tty` gains `tty.background(opts?)`: `"dark"`, `"light"` or `nil`,
asked to the terminal (OSC 11), else from `COLORFGBG`.

## Behavior

- Depth: 0 (no color: the text as it is), 16, 256 or 16777216, from
  `tty.colors()` unless given; colors are downsampled to the nearest the
  depth has. Terminal color names stay palette colors at every depth.
- Nested styles start again after the inner one's reset (as `tty.style`).
- `tty.background` asks only when stdin and stdout are terminals, waits
  at most `opts.timeout` (0.1 s), and follows the query with a cursor
  position request so a terminal that does not answer OSC 11 ends the
  wait at once. The answer is kept for the process.
- Adaptive colors without a known background use `dark`.

## Technical design

Pure Lua. The palette, the nearest-color searches and the SGR codes move
from `@std.tty` to here; `tty.style` paints through `color.paint` (same
output). `@std.color` loads `@std.tty` only when a style needs the
terminal's depth or background, so the two modules do not load each
other at start.

## Testing strategy

`tests/std/color_test.lua`: parsing every form (and errors), round trips
between RGB, HSL and hex, manipulation results, WCAG contrast against
known pairs, nearest palette indexes, painting at each depth (exact
escapes), styles, `with`, nested styles, themes, adaptive colors with a
given background, gradients; `tty.background` on the pseudo-terminal
helper (an answer, no answer) and from `COLORFGBG`. `tests/std/tty_test.lua`
keeps passing unchanged. Runs as a binary on the three targets.

## Success criteria

1. The prototype's help can be reproduced with a theme of a few lines.
2. `tty.style`'s output is byte for byte what it was.

## Decisions

1. Terminal color names (`red`, `bright_blue`) are palette colors, so
   they follow the user's terminal theme; CSS names are RGB values.
2. **`@std.color` does not load `@std.tty` at start**: `tty` paints
   through `color`, and `color` asks `tty` for the depth and the
   background only when a style is used, so neither waits on the other.
3. **Lighten, darken, saturate and desaturate change HSL by an absolute
   amount** (as Sass), and `mix` is linear in RGB: simple to predict.
4. **`is_dark` uses the WCAG luminance threshold (0.179)**, where white
   and black text have the same contrast.
5. **The background query** waits for the cursor position answer that
   follows it, so a terminal that ignores OSC 11 costs no timeout;
   `opts.env` reads `COLORFGBG` from a table (tests, other processes).
6. `tty.style` accepts every color `color.parse` takes; "purple" is now a
   color (CSS), so `tty_test` checks a misspelling instead.

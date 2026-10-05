# Spec: `@std.tty`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
(id `std-tty`).

## Objective

Everything a terminal program needs: whether output is a terminal, its
size and resizes, colors that respect the user's settings, raw mode that
is always restored, key reading, cursor and screen control, hyperlinks.
The base of `@std.cli` and `@std.log`.

## API

```lua
local tty = require("@std.tty")

if tty.is_terminal(io.stdout) then … end
local cols, rows = tty.size()
tty.on_resize(function(cols, rows) redraw() end)
print(tty.style("error", {fg = "red", bold = true}), tty.colors())   -- 0, 16, 256 or 16777216
tty.raw(function()
    while true do
        local key = tty.read_key({timeout = 1})
        if key == "ctrl+c" or key == "q" then break end
    end
end)                                          -- the terminal is restored, even on errors
io.write(tty.hyperlink("https://luna.dev", "docs"))
```

| Function | Result |
|---|---|
| `is_terminal(stream?)` | stdin/stdout/stderr, an `@std.fs` file or a descriptor |
| `size(stream?)`, `on_resize(fn)` | Columns and rows; a handler for SIGWINCH (through `@std.signal`) |
| `colors(stream?)` | The color depth to use (see Behavior) |
| `style(text, spec)`, `strip(text)`, `width(text)` | Styled text (`fg`, `bg` as names, 0–255 or `"#rrggbb"`; `bold`, `dim`, `italic`, `underline`, `inverse`, `strike`); text without escapes; display width |
| `raw(fn)`, `read_key(opts?)` | Raw mode around `fn`; one key: a character, or a name (`up`, `enter`, `escape`, `backspace`, `f1`…, `ctrl+a`, `alt+x`) |
| `cursor` (`move(col, row)`, `up/down/left/right(n)`, `hide()`, `show()`, `save()`, `restore()`, `position()`), `screen` (`clear()`, `clear_line()`, `alternate(fn)`) | Escape sequences, written to stdout |
| `hyperlink(url, text)` | OSC 8 link (plain text when not supported) |

## Behavior

- Colors: none when `NO_COLOR` is set (any value) or the stream is not a
  terminal; `FORCE_COLOR` forces them (`0`–`3` choose the depth);
  otherwise the depth comes from `COLORTERM` (`truecolor`/`24bit`) and
  `TERM` (`*-256color`, `dumb`). `style` downsamples colors to the depth
  available.
- `raw(fn)` restores the terminal when `fn` returns, raises, or the
  process gets INT, TERM, HUP or TSTP (handlers through `@std.signal`,
  restored afterwards); on TSTP/CONT it leaves raw mode while stopped.
- Without a terminal, `raw` and `read_key` fail with
  `nil, message, "not_terminal"`.

## Technical design

Mixed module: termios, `ioctl(TIOCGWINSZ)` and key decoding (escape
sequences with a short timeout) in C; styles and the color policy in
Lua; widths through `@std.utf8`.

## Testing strategy

`tests/std/tty_test.lua`: the color policy from environments (a table of
cases), `style`/`strip`/`width`, key decoding from byte sequences (fed
through a pipe), size and raw mode on a pseudo-terminal created with
`openpty` by the test's helper (compiled with `luna cc` on the spot),
restoration after an error and after SIGTERM. Runs as a binary on the
three targets.

## Success criteria

1. After `raw(fn)` ends in any way (return, error, INT, TERM), the
   terminal's settings equal those before.

## Decisions

1. `NO_COLOR` wins over everything except an explicit `FORCE_COLOR`
   (as no-color.org and force-color.org specify).

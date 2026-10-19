# Spec: `@std.shlex`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-shlex`).

## Objective

Split a command line into words the way a POSIX shell does, and quote
words so a shell reads them back unchanged — without running a shell.

## API

```lua
local shlex = require("@std.shlex")

shlex.split([[cc -o "my app" main.c 'a b' c\ d]])  --> {"cc", "-o", "my app", "main.c", "a b", "c d"}
shlex.quote("it's")                                 --> [['it'"'"'s']]
shlex.join({"echo", "a b", "$HOME"})                --> [[echo 'a b' '$HOME']]
```

| Function | Result |
|---|---|
| `shlex.split(s, opts?)` | The words, or `nil, message, "invalid"` (unterminated quote or trailing backslash, with the position); `opts.comments` drops `#` comments |
| `shlex.quote(word)` | The word unchanged if it only has safe characters, else single-quoted |
| `shlex.join(words)` | Quoted words joined by spaces |

## Behavior

- POSIX quoting rules: single quotes are literal; double quotes keep
  `\"`, `\\`, `` \` ``, `\$` and `\<newline>` escapes; a backslash outside
  quotes escapes the next character; `\<newline>` joins lines.
- No expansion of any kind (`$VAR`, globs, `~`, command substitution):
  they stay literal text.
- `split(join(words))` returns `words` for any list of strings.

## Technical design

Lua module, a small state machine.

## Testing strategy

`tests/std/shlex_test.lua`: Python's `shlex` POSIX-mode test cases
adapted; quoting round trips over random strings with every special
character; errors with positions. Runs as a binary on the three targets.

## Success criteria

1. `split(join(x)) == x` for random lists of words.

## Decisions

1. A `#` starts a comment only at the start of a word, as in a POSIX
   shell (`a#b` is one word). CPython's `shlex` also ends a word at `#`;
   that one case of its suite is left out of the test, the other 61 pass.
2. Inside double quotes a backslash escapes `"`, `\`, `$`, `` ` `` and a
   newline (POSIX); before any other character it stays.
3. `quote` keeps words of letters, digits and `@%+=:,./_-` as they are
   (CPython's safe set) and single-quotes everything else, including the
   empty word (`''`).

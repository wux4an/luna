---
title: Environment variables
order: 30
---

# Environment variables

Luna reads the variables below. None of them is required. Each row names the commands that read it.

## Cache

| Variable | Used by | Meaning |
|---|---|---|
| `LUNA_CACHE_DIR` | `luna build`, and the commands that run LuaLS | The cache directory. It comes first. |
| `XDG_CACHE_HOME` | the same | The base of the cache: the cache is `$XDG_CACHE_HOME/luna`. Used when `LUNA_CACHE_DIR` is not set. |
| `HOME` | the same | The base of the cache: the cache is `$HOME/.cache/luna`. Used when neither of the two above is set. |
| `LUNA_OFFLINE` | `luna add`, `tidy`, `run`, `test` and `build` | Not empty or `0`: never use the network. A locked file that is not in the cache is error `E1207`. |

The cache keeps the compiled Lua runtime and the compiled @std modules that `luna build` reuses. It also keeps the files that LuaLS needs for `luna lint`, `luna fmt`, `luna doc` and `luna lsp`. When none of the three variables is set, these commands stop with a message that names `LUNA_CACHE_DIR` and `HOME`.

## Language

| Variable | Used by | Meaning |
|---|---|---|
| `LUNA_LANG` | every command | The language of messages and help: `en`, `es`, `pt`, `fr`, `it`, `ro` or `ca`. |
| `LC_ALL`, `LC_MESSAGES`, `LANG` | every command | The language when `LUNA_LANG` is not set. The first one that is set and not empty decides. |

For example, `LUNA_LANG=es luna --help` prints the help in Spanish. Code is not translated: the names of commands, flags and error codes are the same in every language.

## Checks

| Variable | Used by | Meaning |
|---|---|---|
| `LUNA_LINT` | `luna build`, `luna run`, `luna test` | `off`, `0`, `false` or `no` turns off the linter's checks in these commands: the refusal of a build, and the help after a failure. `luna lint` still runs. |

## Logs

| Variable | Used by | Meaning |
|---|---|---|
| `LUNA_LOG` | [`@std.log`] | The lowest level and the levels of named modules: `LUNA_LOG=debug,db=warn`. Levels are `trace`, `debug`, `info`, `warn`, `error` and `off`. |
| `LUNA_LOG_FORMAT` | [`@std.log`] | `text` (the default) or `json`. |

These variables win over the options that the program passes to [`@std.log`]. A program can set them only for itself, so the person who runs it can always see more.

## Terminal colors

| Variable | Meaning |
|---|---|
| `NO_COLOR` | Not empty: no colors. See [no-color.org](https://no-color.org). |
| `FORCE_COLOR` | Not empty: colors even when the output is not a terminal. `0` to `3` choose the depth: none, 16, 256 or 16 million colors. |
| `COLORTERM` | `truecolor` or `24bit`: 16 million colors. |
| `TERM` | `*-256color` gives 256 colors. `dumb` gives none. |
| `COLORFGBG` | The background color, when the terminal does not report it. |
| `COLUMNS` | The width of the help, when the output is not a terminal. |

## Building luna

| Variable | Used by | Meaning |
|---|---|---|
| `LUNA_JOBS` | `xmake` | The number of parallel jobs in the Docker container that builds luna. The default is `2`. |

## Set by luna

Luna sets `LUNA_TRACE` for its own `--watch` mode, and removes it before a program runs. Do not set it yourself.

## Not read by luna

Luna never runs a program that it finds in `PATH`. `luna build`, `luna lint` and `luna fmt` use the tools that come with luna. A program can find and run programs in `PATH` with [`@std.process`].

## See also

- [The luna command](cli.md): the flags of each command.
- [Luna.toml](toml.md): the settings that a project keeps in its own file.

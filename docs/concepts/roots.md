---
title: Projects and roots
order: 30
---

# Projects and roots

A project is a directory with a `Luna.toml` file. Its root is the nearest directory with that file, looking up from the folder of the entry point. If no such file exists above the entry point, the root is the folder of the entry point itself.

The root decides three things: where luna looks for your modules, which settings apply, and how file names appear in messages.

## Finding the root

Luna finds the root from the entry point, not from your working folder. So `luna run` gives the same result from the project's root and from any folder inside it. In a project made by `luna init`, the entry point is `src/main.lua`. Here is an error in `src/greet.lua`, from the root:

```sh
luna run
```

```text
error[E0299]: no name given
  --> src/greet.lua:4
   |
 4 |   error("no name given")
   |   ^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: `luna --explain E0299`
stack traceback:
	[C]: in function 'error'
	src/greet.lua:4: in function 'hello'
	src/main.lua:2: in main chunk
```

Run it from `src` with `cd src && luna run`, and the message names the same file: `src/greet.lua:4`.

## Finding modules

`luna run` looks for a module in two places: the folder of the entry point, and its `lib/` folder. A name with a dot is a folder path, so `require("util.text")` loads `util/text.lua`. The search paths come from the entry point, not from your working folder.

`luna test` adds the folder of the entry point to the search path of each test file. That is why a test in `tests/` can `require("greet")` and load `src/greet.lua`.

## Why file names are relative to the root

A message names a file as `src/greet.lua`, relative to the root, and not as an absolute path. Two things depend on that:

- The same error text appears from any folder. Your editor, your terminal and a continuous integration job see the same message.
- `luna build` writes the file names into the binary. Because the names are relative to the root, two copies of one project in different folders give the same bytes. [One binary](binary.md) explains why that matters.

The alternative is the full path that the operating system gives. It is more exact, but it changes with the folder where the project lives.

## Settings

Luna reads the settings from the `Luna.toml` of the root. Each section of that file has its own entry in the [reference](../reference/toml.md).

See also: [Your first project](../start/project.md) for the files that `luna init` writes.

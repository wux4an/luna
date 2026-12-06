---
title: Your first project
order: 30
---

# Your first project

By the end you have a project with a passing test, a standalone binary in `dist/`, and a binary for another CPU.

A project is a directory with a `Luna.toml` file. Luna finds the project from any directory inside it. [Projects and roots](../concepts/roots.md) explains how.

1. Create a project named `hello`.

   ```sh
   luna init hello
   ```

   ```text
   created project "hello" in hello
     Luna.toml
     README.md
     .gitignore
     .editorconfig
     .luarc.json
     src/main.lua
     src/greet.lua
     tests/greet_test.lua
     .git/  (an empty git repository)

   next steps:
     cd hello
     luna run
     luna test
     luna build
   ```

   `luna init` never overwrites a file. These are the files it writes:

   | File | What it is for |
   |---|---|
   | `Luna.toml` | The project's settings: its name, its entry point, its build and its tests. The defaults are commented out. |
   | `src/main.lua` | The entry point. `luna run` runs it, and `luna build` turns it into a binary. |
   | `src/greet.lua` | A module. `src/main.lua` loads it with `require("greet")`. |
   | `tests/greet_test.lua` | A test. `luna test` runs it and reports each failure. |
   | `README.md`, `.gitignore` | A readme, and the files that git ignores, such as `dist/`. |
   | `.editorconfig`, `.luarc.json` | Settings for editors: the code style of `luna fmt`, and Lua 5.1 for LuaLS. |
   | `.git/` | An empty git repository. |

2. Run the entry point.

   ```sh
   cd hello
   luna run
   ```

   ```text
   Hello, world!
   ```

   Arguments after `--` go to the script. Pass `Luna` as the name:

   ```sh
   luna run -- Luna
   ```

   ```text
   Hello, Luna!
   ```

3. Run the test.

   ```sh
   luna test
   ```

   ```text
   tests/greet_test.lua (0.18 s)
     ✓ greets by name

   src/greet.lua (0.18 s)
     ✓ doc: greet.hello (block 1)

   2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
   ```

   Now break the test on purpose. In `tests/greet_test.lua`, change `"Hello, Luna!"` to `"Hello, Lua!"`, then run `luna test` again:

   ```text
   tests/greet_test.lua (0.26 s)
     ✗ greets by name
         tests/greet_test.lua:5: expected "Hello, Lua!", got "Hello, Luna!"

   src/greet.lua (0.18 s)
     ✓ doc: greet.hello (block 1)

   failures:
     tests/greet_test.lua › greets by name
         tests/greet_test.lua:5: expected "Hello, Lua!", got "Hello, Luna!"
     = note: `luna --explain E0801`

   2 test(s) in 2 file(s): 1 passed, 1 failed (0.3 s)
   ```

   The failure names the file and the line. Change the text back to `"Hello, Luna!"` and the test passes again.

4. Build a binary.

   ```sh
   luna build
   ```

   ```text
   ☾ luna build  hello 0.1.0 · speed · linux/amd64
     ✓ resolve     lua: src/main.lua + 1 module
     ✓ compile     3 objects
     ✓ link        266 KB
   ● built hello 0.1.0 in 4.1 s
     dist/hello   266 KB
   ```

   On a terminal, `luna build` draws one live line at the bottom (a moon that fills, a bar, the percentage and the step that runs) and keeps each finished step above it. In a pipe, in CI or with `NO_COLOR`, there is no live line: the steps are plain lines. `-q` prints only errors.

   Luna writes `dist/hello`. Run it on this machine, where Luna is not needed to run it:

   ```sh
   ./dist/hello Luna
   ```

   ```text
   Hello, Luna!
   ```

5. Build the same project for an arm64 machine.

   ```sh
   luna build -t linux/arm64 -o dist/hello-arm64
   ```

   ```text
   ☾ luna build  hello 0.1.0 · speed · linux/arm64
     ✓ resolve     lua: src/main.lua + 1 module
     ✓ compile     3 objects
     ✓ link        270 KB
   ● built hello 0.1.0 in 0.3 s
     dist/hello-arm64   270 KB
   ```

   The first build for a target takes a few seconds. Luna compiles the Lua runtime for that target once and keeps it in a cache. The ELF header of the file names the CPU:

   ```sh
   luna readelf -h dist/hello-arm64 | grep Machine
   ```

   ```text
     Machine:                           AArch64
   ```

   This binary runs on an arm64 Linux machine, not on this x86_64 one. [Targets](../concepts/targets.md) lists the targets luna builds for.

Next: [Set up your editor](editors.md).

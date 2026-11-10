---
title: A tour of Lua
order: 20
---

# A tour of Lua

This tour teaches the whole Lua 5.1 language that luna runs. It is for readers who know another programming language and have not used Lua before. By the end you can read and write any Lua 5.1 program, and you know how each feature behaves.

Each page has small examples with the results shown. Run them, change them, and see what happens. Every page stands alone, so you can read them in any order, but the order below builds up from the basics.

Luna runs Lua 5.1. Later versions of Lua add features that Lua 5.1 does not have, so code written for them may not run here. The [Lua 5.1 traps](gotchas.md) page lists the differences that surprise people most.

To run an example, save it in a file and pass the file to `luna run`:

```sh
luna run example.lua
```

The pages go in this order:

1. [Values and types](values.md)
2. [Variables, scope and operators](variables.md)
3. [Tables](tables.md)
4. [Functions](functions.md)
5. [Control flow](control.md)
6. [Strings and patterns](strings.md)
7. [Errors](errors.md)
8. [Modules and require](modules.md)
9. [Metatables and objects](objects.md)
10. [Coroutines](coroutines.md)
11. [Lua 5.1 traps](gotchas.md)

The command `luna --tour` serves luna's documentation, including this tour, on your computer.

Next: [Values and types](values.md).

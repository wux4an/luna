---
title: A tour of Lua
order: 20
---

# A tour of Lua

This tour teaches the Lua that luna runs. It is for readers who know another programming language and have not used Lua before. Each page has examples with the results shown. Run them, change them, and see what happens.

Luna runs Lua 5.1. Later versions of Lua add features that Lua 5.1 does not have, so code written for them may not run here. The [Lua 5.1 traps](gotchas.md) page lists the differences that surprise people most.

To run an example, save it in a file and pass the file to `luna run`:

```sh
luna run example.lua
```

The pages go in this order:

1. [Values and strings](values.md)
2. [Tables](tables.md)
3. [Functions and closures](functions.md)
4. [Control flow and loops](control.md)
5. [Errors](errors.md)
6. [Modules and require](modules.md)
7. [Metatables and objects](objects.md)
8. [Coroutines](coroutines.md)
9. [Lua 5.1 traps](gotchas.md)

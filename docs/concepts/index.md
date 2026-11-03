---
title: Concepts
order: 50
---

# Concepts

These pages explain why luna works as it does. They cover what the executable holds, how a program runs and is built, how the standard library handles errors, and what luna does by default to keep your program safe. Each page gives the decision, the alternative luna did not take, and the cost.

Read them when you want to know the reason behind a behavior. To learn the commands, read [Start here](../start/index.md). To do a task, read the [How-to guides](../guides/index.md).

1. [One binary](binary.md) explains what the `luna` executable holds.
2. [Run and build](runtime.md) explains how one runtime serves `luna run` and every binary.
3. [Projects and roots](roots.md) explains how luna finds your project.
4. [The standard library](std.md) explains the module names and the error convention.
5. [Error codes](errors.md) explains the codes that luna prints.
6. [Concurrency](async.md) explains tasks, and where a wait cannot happen.
7. [Safe defaults](safety.md) lists the limits that are on by default.
8. [Targets](targets.md) explains the platforms that luna builds for.

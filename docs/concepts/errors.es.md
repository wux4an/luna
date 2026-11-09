---
title: Códigos de error
order: 50
---

# Códigos de error

Cada mensaje que imprime luna tiene un código, como `E0201`. El código indica el tipo de problema, y se mantiene igual de una versión a otra. Consulta un código con `luna --explain`. Imprime qué significa el código, un ejemplo y la solución:

```sh
luna --explain E0201
```

```text
E0201 call-nil: a call of a variable that holds nil
```

El código también tiene un nombre, `call-nil` en este caso. `luna --explain` acepta el código o el nombre.

## Tres tipos de código

- **E** es un error. Luna se detiene, y el programa no se ejecuta o no termina. `E0102` es un error de sintaxis. `E0204` es una llamada a un campo que contiene `nil`.
- **W** es una advertencia que luna emite por su cuenta, por ejemplo sobre los lints de un programa al compilarlo. `W0401` es uno de ellos.
- **L** es un lint. Los lints provienen de `luna lint`, que revisa tu código antes de ejecutarlo. Cada lint pertenece a un grupo, y el grupo fija el nivel por defecto.

Los códigos E se agrupan por parte de luna. `E00` cubre archivos y procesos. `E01` cubre la sintaxis de Lua. `E02` cubre los errores en tiempo de ejecución. `E03` cubre los módulos, `E04` `luna build`, `E05` `@std.embed`, `E06` los proyectos, `E07` la línea de comandos, `E08` `luna test` y `E09` `luna fmt`.

## Grupos y niveles de lint

Los grupos de lint son los de Clippy, y cada uno tiene un nivel por defecto:

| Grupo | Nivel por defecto | Qué encuentra |
|---|---|---|
| `correctness` | deny | Código incorrecto. Falla en tiempo de ejecución, o no hace lo que dice. |
| `suspicious` | warn | Código que probablemente es incorrecto. |
| `style` | warn | Código que funciona, pero se lee mal. |
| `complexity` | warn | Código más complicado de lo necesario. |
| `perf` | warn | Código que hace más trabajo del necesario. |
| `pedantic` | allow | Reglas estrictas que vienen desactivadas por defecto. |
| `annotations` | warn | Anotaciones de LuaLS incorrectas o que faltan. |
| `doc` | warn | Problemas de documentación, como un enlace a un nombre que no existe. |

Un nivel es `allow`, `warn` o `deny`. `deny` convierte el lint en un error. Cambia un nivel en `[lint.levels]` de `Luna.toml`, o en la línea de comandos con `-A` (allow), `-W` (warn) y `-D` (deny). El comando `luna lint -D warnings` convierte cada advertencia en un error, lo que resulta útil en un trabajo de integración continua.

## Los errores detienen una compilación

`luna build` rechaza un programa que tiene un lint de nivel error. Indica el lint y el código, y no compila nada:

```text
error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

La opción `--no-lint` compila el programa de todos modos. Úsala solo cuando sepas que el lint no aplica.

## Por qué códigos

Un mensaje con código puede consultarse, enlazarse desde la documentación y mantenerse estable. El texto de un código puede mejorar en una versión posterior, pero su significado no cambia. Para ver todos los códigos y lints, lee la [referencia de códigos](../reference/codes.md). Para ver los lints y sus niveles, ejecuta `luna lint --list`.

Consulta también: [Tu primer programa](../start/hello.md), donde lees un error y lo explicas.

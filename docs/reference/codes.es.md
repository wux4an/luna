---
title: Códigos de error y de lint
order: 50
---

# Códigos de error y de lint

Cada mensaje que imprime luna tiene un código, como `E0299` o `L1002`. Un código conserva su significado para siempre. Un nombre, como `unchecked-result`, designa lo mismo, y luna lo acepta en cualquier lugar donde acepta un código.

## Los tres tipos

| Prefijo | Tipo | Significado |
|---|---|---|
| `E` | Error | Luna se detiene. |
| `W` | Advertencia | Luna la informa y sigue. |
| `L` | Lint | Lo encuentra el linter de `luna lint`. Su nivel indica si es un error, una advertencia o si queda en silencio. |

El número tiene cuatro dígitos. El primero agrupa los códigos de un área. Por ejemplo, `E0201` a `E0299` son los errores de un programa en ejecución, y `L1000` a `L1054` son los lints del grupo de corrección.

## Niveles de lint

Un lint tiene uno de tres niveles: `allow` (silencioso), `warn` (una advertencia) o `deny` (un error, que hace que `luna lint` termine con `1`). Cada grupo tiene un nivel por defecto:

| Grupo | Nivel por defecto | Qué encuentra |
|---|---|---|
| `correctness` | `deny` | Código que falla o se comporta mal al ejecutarse. |
| `suspicious` | `warn` | Código que probablemente está mal. |
| `style` | `warn` | Código que funciona pero se lee mal. |
| `complexity` | `warn` | Código que puede ser más simple. |
| `perf` | `warn` | Código lento sin motivo. |
| `pedantic` | `allow` | Comprobaciones estrictas que la mayoría del código no necesita. |
| `annotations` | `warn` | Errores en las anotaciones `---@`. |
| `doc` | `warn` | Problemas en los comentarios de documentación y en las guías. |

Cambia un nivel en la tabla [`[lint.levels]`](toml.md), o con `-A`, `-W` y `-D` en la línea de comandos. Consulta [Configura el linter](../guides/lint.md).

## Busca un código

Ejecuta `luna --explain` con un código o un nombre. Imprime lo que significa el código, un ejemplo y la solución:

```sh
luna --explain E0299
```

```text
E0299 error-raised: an error the program raised itself (`error(...)`)

The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.
...

```

La explicación de un lint funciona igual. Con su nombre:

```sh
luna --explain unchecked-result
```

```text
L2050 unchecked-result: the `nil, message, code` of an @std function is dropped

@std functions that can fail return `nil, message, code`
(internals/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.
...
```

Para listar cada lint con su grupo y su nivel por defecto, ejecuta `luna lint --list`. La lista completa de códigos, con un ejemplo y una solución para cada uno, está en `internals/errors.md` del repositorio.

## Ver también

- [Solución de problemas](../help/troubleshooting.md): los mensajes que es más probable que veas, y qué hacer con ellos.
- [El comando luna](cli.md): las opciones de `luna lint` y de `luna --explain`.

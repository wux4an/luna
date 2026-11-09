---
title: Configurar el linter
order: 40
---

# Configurar el linter

`luna lint` revisa el código Lua en busca de errores, equivocaciones y problemas de estilo. Cada hallazgo tiene un código, un nombre, un grupo y un nivel. El nivel decide si el hallazgo es un error, un aviso o no se muestra. Esta guía muestra cómo leer los hallazgos, cambiar sus niveles y corregir lo que luna puede corregir.

## Ejecutar el linter

Ejecuta `luna lint` en un proyecto (un directorio con un `Luna.toml`, o dentro de uno) para revisar sus archivos. Fuera de un proyecto, `luna lint` sin rutas falla con el error `E0612`; indica los archivos o directorios que quieres revisar. Pasa una ruta para revisar solo ese archivo o directorio:

```sh
luna lint
luna lint src/typo.lua
```

Este archivo tiene un campo mal escrito, `raed` en vez de `read`:

```text
local fs = require("@std.fs")
print(fs.raed("x"))
```

La salida por defecto muestra el código, la línea del código y una nota con el nombre y el grupo:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

La opción `--format short` imprime una línea por cada hallazgo. Es útil en editores y en scripts:

```sh
luna lint --format short src/typo.lua
```

```text
src/typo.lua:2:10: error[L1002]: Undefined field `raed`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Usa `luna --explain` con el código o el nombre para leer qué significa el lint y cómo corregirlo. Por ejemplo, `luna --explain L1002` y `luna --explain undefined-field` explican el mismo lint.

## Cambiar el nivel en una sola ejecución

Cada opción acepta un código, un nombre o un grupo:

- `-A` (allow, permitir) silencia el lint.
- `-W` (warn, avisar) lo informa como aviso.
- `-D` (deny, denegar) lo convierte en error.

`-D warnings` convierte cada aviso en un error. Úsalo en CI para que un aviso haga fallar la compilación. Este archivo tiene una variable local sin usar:

```lua no-run
local unused = 1
print("hi")
```

```text
src/unused.lua:1:7: error[L3001]: Unused local `unused`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

El mismo archivo con `-A unused-local` no da ninguna salida:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

El código de salida de `luna lint` es `1` cuando hay un error, y `0` en otro caso. Los avisos no cambian el código de salida, salvo que `-D` los convierta en errores. La salida por defecto del mismo archivo muestra el aviso:

```text
warning[L3001]: Unused local `unused`.
  --> src/unused.lua:1:7
   |
 1 | local unused = 1
   |       ^^^^^^
   |
   = note: `unused-local` (style): `luna --explain L3001`

luna lint: 0 error(s), 1 warning(s) in 1 file(s)
```

## Definir los niveles en Luna.toml

Define los niveles de un proyecto en `[lint.levels]`. Una clave es un código, un nombre o un grupo, y su valor es `"allow"`, `"warn"` o `"deny"`:

```toml
[lint.levels]
pedantic = "warn"
unused-local = "allow"
L3005 = "deny"
```

Las opciones de la línea de comandos tienen prioridad sobre `Luna.toml`. Los grupos y sus niveles por defecto están en [Códigos de error y de lint](../reference/codes.md).

## Silenciar una línea

Cuando un hallazgo es correcto en una línea, silénciala con un comentario encima de la línea. Usa el nombre del lint después de los dos puntos:

```lua no-run
---@diagnostic disable-next-line: undefined-field
print(require("@std.fs").raed("x"))
```

Con el comentario, `luna lint` no informa nada de este archivo:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

## Corregir lo que luna puede corregir

`luna lint --fix` aplica las correcciones seguras. Después informa de lo que queda. Por ejemplo, quita `= nil` de una variable local que empieza sin valor, y convierte `not (x == 2)` en `x ~= 2`. Antes de la corrección, el archivo era:

```text
local x = nil
local y = 1
print(y)
print(not (x == 2))
```

```text
luna lint: fixed 2 problem(s) in 1 file(s)
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Después de la corrección, el archivo queda así:

```lua no-run
local x
local y = 1
print(y)
print(x ~= 2)
```

## Detener una compilación por un error

`luna build` ejecuta el linter antes de compilar un programa. Un hallazgo con el nivel `deny` detiene la compilación, y la compilación lo informa con el código `E0412`:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Corrige el hallazgo, o compila con `--no-lint` cuando debas compilar el programa de todos modos. Lo mismo vale para `luna run` y `luna test`: tras un fallo, muestran la línea de ayuda del linter, y `--no-lint` la desactiva.

## Omitir archivos

Añade patrones glob a `exclude` en `[lint]` para omitir archivos y directorios. Los patrones son relativos al proyecto:

```toml
[lint]
exclude = ["vendor/**"]
globals = ["love"]
```

`globals` lista los nombres globales que define el proyecto. El linter no los informa como no definidos.

## Qué puede salir mal

- `luna lint` no informa nada de un archivo que tiene un problema: comprueba que el archivo está dentro de las rutas que indicas, y que `exclude` no lo coincide.
- El linter necesita un directorio de caché. Sin `HOME`, `LUNA_CACHE_DIR` o `XDG_CACHE_HOME`, se detiene con un error. Consulta [Variables de entorno](../reference/environment.md).
- `LUNA_LINT=off` desactiva las comprobaciones de `luna build`, `luna run` y `luna test`. `luna lint` sigue funcionando.

## Ver también

- [Códigos de error y de lint](../reference/codes.md): los grupos, los códigos y sus niveles.
- [Luna.toml](../reference/toml.md): la tabla `[lint]`.
- [Dar formato al código](format.md): el diseño del código, que el linter también revisa.

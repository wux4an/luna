---
title: Ejecutar las tareas de un proyecto
order: 80
---

# Ejecutar las tareas de un proyecto

Un proyecto repite algunos trabajos: generar un archivo, comprobarlo todo antes de un commit, construir la versión final. Dale un nombre a cada trabajo en `Luna.toml` y ejecútalo con `luna task <nombre>`. Luna ejecuta las tareas una por una, sin shell, de la misma forma en todos los sistemas. Esta guía muestra cómo declarar tareas, unirlas, pasarles argumentos y leer un fallo.

## Declarar una tarea

Una tarea es una tabla dentro de `[tasks]`, y su clave es su nombre. Una tarea ejecuta un archivo Lua con `script`, o a luna mismo con `luna`:

```toml
[tasks.gen]
desc = "Write build/version.txt"
script = "scripts/gen.lua"

[tasks.test]
desc = "Run the tests"
luna = ["test"]
```

`luna = ["test"]` ejecuta `luna test`. `script = "scripts/gen.lua"` ejecuta `luna run scripts/gen.lua`, desde la raíz del proyecto, así que el script ve los mismos módulos que tu propio `luna run`. Una tarea tiene como máximo una de las claves `script` y `luna`.

Ejecuta `luna task` sin nombre para listar las tareas, ordenadas por nombre. La lista muestra la `desc` de cada una:

```sh
luna task
```

```text
gen   Write build/version.txt
test  Run the tests
```

Ejecuta una tarea con su nombre:

```sh
luna task gen
```

```text
▸ gen
```

Luna imprime el encabezado `▸ gen` en stderr antes de cada tarea. La tarea usa la entrada y la salida de la terminal. Un nombre usa letras minúsculas y dígitos, con `_`, `:` y `-` después del primer carácter, y como máximo 64 caracteres: `db:seed` y `gen-docs` son nombres válidos. Un `desc` es una sola línea de texto, sin caracteres de control.

## Ejecutar otras tareas antes

`depends` lista las tareas que se ejecutan antes de esta, en el orden escrito. Una tarea con solo `depends` es un grupo: ella misma no ejecuta nada.

```toml
[tasks.check]
desc = "Generate, then test"
depends = ["gen", "test"]
```

Cada tarea se ejecuta una sola vez, aunque varias dependan de ella. Usa `--dry-run` para ver el orden sin ejecutar nada:

```sh
luna task check --dry-run
```

```text
gen
test
check
```

Un grupo imprime su encabezado cuando le llega el turno, después de sus `depends`. En el ejemplo, `check` imprime su encabezado al final.

## Ejecutar varias tareas

Da varios nombres para ejecutarlos en el orden indicado. Una tarea que ya se hizo en la misma llamada no se ejecuta de nuevo, así que `luna task gen check` ejecuta `gen` una sola vez:

```sh
luna task gen check
```

## Pasar argumentos a una tarea

Pon los argumentos después de `--`. Van a la única tarea que nombraste, nunca a sus `depends`:

```sh
luna task gen -- --fast
```

Una tarea `script` los lee en `arg` y `...`. Una tarea `luna` los recibe después de sus propios argumentos, así que `luna task test -- --filter fs` ejecuta `luna test --filter fs`. Los argumentos después de `--` necesitan exactamente un nombre de tarea (un nombre repetido cuenta una vez), y esa tarea debe ejecutar un `script` o `luna`, no solo agrupar otras. Si no, luna imprime un error de uso y termina con `2`.

## Definir el entorno

`env` agrega variables al entorno de la tarea. Luna define `LUNA_TASK` con el nombre de la tarea en cada tarea, para que un script pueda saber cómo se inició:

```toml
[tasks.release]
desc = "Binaries for two targets"
depends = ["check"]
luna = ["build", "-t", "linux/amd64", "-t", "linux/arm64"]
env = { DEMO_RELEASE = "1" }
```

Un script lee la variable con [`env.get`]:

```lua no-run
local env = require("@std.env")

print(env.get("LUNA_TASK")) --> "gen"
```

La tarea también ve las variables del proceso que inició `luna task`. Una tarea no puede ejecutar un programa del sistema. Si un trabajo necesita uno, inícialo desde un `script` con [`@std.process`]. Luna define también `LUNA_TASK_STACK` con las tareas en ejecución, cada una con la raíz de su proyecto, y `env` no puede cambiarla ni cambiar `LUNA_TASK`. Una tarea que inicia `luna task` de nuevo no puede llegar a una tarea del mismo proyecto que ya se ejecuta: luna la rechaza con `E1002` y muestra el camino. Esto protege de la recursión accidental, a través de luna y de `Luna.toml`; un script que borra la variable (con `env` o `clear_env` para el programa que inicia) queda por su cuenta.

## Leer un fallo

La primera tarea que falla detiene la ejecución. Luna imprime el error `E1007` y termina con el código de salida de esa tarea, así que un script o un trabajo de CI ve el mismo número:

```sh
luna task check
echo "exit code: $?"
```

```text
▸ gen
error[E1007]: task gen failed: exited with code 3
   = note: `luna --explain E1007`
exit code: 3
```

Una tarea que mata una señal termina la ejecución con `128` más el número de la señal. Estos errores también tienen un código:

| Código | Problema |
|---|---|
| `E1001` | Un nombre no es una tarea. El mensaje sugiere el nombre más cercano. |
| `E1002` | Las tareas dependen unas de otras en círculo. El mensaje muestra el círculo completo. Es también el error de una tarea que inicia `luna task` de nuevo y llegaría a una tarea que ya se ejecuta. |
| `E1003` | `depends` nombra una tarea que no existe. |
| `E1004` | El archivo de `script` no existe cuando la tarea está a punto de ejecutarse. |
| `E1005` | Una tarea tiene `script` y `luna` a la vez. |
| `E1006` | Una tarea no tiene nada que ejecutar ni `depends`. |
| `E1007` | Una tarea falló. |
| `E1008` | Un nombre no cumple el patrón. |

Luna comprueba toda la tabla `[tasks]` cuando carga `Luna.toml`, para cualquier comando. Un error de escritura en `depends` o un círculo es un error antes de que se ejecute ninguna tarea. Una tarea anterior puede crear un archivo de `script`, así que un archivo que falta es un error solo cuando su tarea está a punto de ejecutarse.

## Detener con Ctrl-C

Pulsa Ctrl-C para detener una tarea. Luna envía la señal a la tarea y a todo lo que la tarea inició, y las tareas siguientes no se ejecutan. `luna task` termina con la misma señal, así que una shell muestra el código de salida `130` para Ctrl-C. Una tarea puede leer el teclado o cambiar el modo de la terminal: luna le da la terminal mientras se ejecuta.

## Empezar desde un proyecto nuevo

`luna init` escribe una tarea `check` con las partes `fmt`, `lint` y `test`. Ejecuta `luna task check` antes de un commit para comprobar el formato, los lints y las pruebas con un solo comando.

## Ver también

- [Luna.toml](../reference/toml.md): las claves de `[tasks]`, con sus tipos y reglas.
- [El comando luna](../reference/cli.md): las opciones de `luna task`.
- [Configurar un proyecto](config.md): los demás ajustes de `Luna.toml`.

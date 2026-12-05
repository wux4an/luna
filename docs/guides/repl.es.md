---
title: Probar código en el REPL
order: 5
---

# Probar código en el REPL

El REPL es donde escribes Lua y ves sus resultados al instante. Úsalo para probar una idea, explorar una función de [`@std.fs`] o cargar los módulos de tu proyecto y llamarlos. `luna -e` y `luna -` ejecutan código que no está en un archivo.

## Iniciarlo

Ejecuta `luna repl`. Ejecutar `luna` solo, en una terminal, es lo mismo.

```sh
luna repl
```

En una terminal con colores, luna te recibe con una placa, y la luna del día está en su marco. Una terminal estrecha, o sin colores, recibe una sola línea. `luna repl -q` empieza sin bienvenida y termina sin despedida.

```text
> 1 + 1
2
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   Lee un archivo entero y devuelve su contenido como bytes.
```

## Escribir código

- **Una expresión muestra su valor.** `x = 1` no imprime nada y `x` imprime `1`. Varios valores se separan con tabuladores, como lo hace `print`.
- **Una sentencia sin terminar sigue en la línea siguiente.** El prompt `…` se sangra según los bloques abiertos. Pulsa `Alt-Enter` para añadir una línea a una entrada que ya está completa. Una línea vacía tras una entrada abierta la ejecuta, y se muestra el error.
- **Un `local` de nivel superior sigue vivo.** `local fs = require("@std.fs")` en una línea, `fs.read` en la siguiente. Se diferencia de Lua en un punto: un nombre declarado otra vez (`local x = 1`, después `local x = 2`) es una sola variable, así que una función que usó la primera `x` ve la segunda.
- **`_` guarda el último resultado.** `_1`, `_2` y los demás guardan cada uno de sus valores.
- **Una lista de registros es una tabla** cuando cabe en la terminal.
- **Un error se muestra como luna muestra todos**, con su código y el traceback de tu código solamente. La sesión sigue.

Ctrl-C borra la entrada; con la entrada vacía, sale del REPL, como Ctrl-D. Mientras corre código, lo detiene e imprime `interrupted`; lo que corrió antes se queda. El código atascado dentro de una función de C nunca llega a un punto donde luna pueda detenerlo: pulsa Ctrl-C dos veces en un segundo y el REPL termina.

## Teclas

| Tecla | Hace |
|---|---|
| Flechas, `Ctrl-A` / `Ctrl-E`, `Alt-B` / `Alt-F` | mover por carácter, al inicio y al final de la línea, por palabra |
| `Ctrl-W`, `Ctrl-U`, `Ctrl-K`, `Ctrl-Y` | cortar una palabra, hasta el inicio, hasta el final, y pegar |
| `Arriba`, `Abajo` | recorrer el historial por lo que has escrito |
| `Ctrl-R` | buscar en el historial |
| `Tab` | completar un nombre |
| `Ctrl-L` | limpiar la pantalla |
| `Ctrl-C` | borra la entrada; con la entrada vacía, sale |
| `Ctrl-D` | salir, con la entrada vacía |

El historial se guarda en `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), legible solo por ti. Una entrada que empieza con un espacio no se guarda.

## Completar nombres

`Tab` completa lo que de verdad existe: los nombres de tu sesión, los campos de un valor (`string.fo` pasa a `string.format`) y, dentro de `require("…")`, los módulos de [`@std`] y de tu proyecto. luna lee los nombres sin llamar a ninguna función tuya.

Un candidato se inserta. Con varios, luna inserta lo que comparten y muestra un menú bajo la línea. `Tab` y las flechas se mueven por él, `Enter` toma el nombre y `Escape` lo cierra. El menú dice qué es el nombre seleccionado y, cuando luna lo sabe, su resumen.

Dentro de una llamada a una función documentada, una pista atenuada tras la línea muestra su firma: `fs.read(` muestra `@std.fs.read(path)`. La documentación se construye en segundo plano la primera vez que se pide, así que el prompt nunca espera.

## Comandos

Una línea que empieza con `:` es un comando del REPL.

| Comando | Hace |
|---|---|
| `:help` | las teclas y los comandos |
| `:doc <nombre>` | la documentación de un nombre, como la muestra `luna doc`: `:doc @std.fs.read`, `:doc greet.hello`, `:doc fs.read` |
| `:load <archivo>` | ejecuta un archivo en la sesión: sus globales pasan a ser de la sesión, sus locales siguen siendo suyos |
| `:reload [módulo]` | olvida un módulo, o todos los del proyecto que están cargados, para que el siguiente `require` lo ejecute otra vez |
| `:reset` | empieza de nuevo con una sesión nueva |
| `:clear` | limpia la pantalla |
| `:quit` | sale |

## Tareas

Una tarea que [`@std.async`] inició sigue corriendo mientras escribes, y lo que imprime aparece sobre el prompt. Una expresión cuyo valor es una tarea se espera, y se imprimen sus resultados:

```text
> local async = require("@std.async")
> async.spawn(function() async.sleep(1) return 42 end)
42
```

Asigna la tarea para conservarla sin esperar: `t = async.spawn(…)`.

## En un proyecto

Iniciado dentro de un proyecto (un directorio con `Luna.toml`, o debajo de uno), el REPL encuentra los módulos como lo hace `luna run`: el directorio de la entrada, su `lib/`, las bibliotecas de `Luna.lock` y los módulos que genera `build.lua`. La entrada en sí no se ejecuta.

```sh
cd my-project
luna repl
```

```text
> local greet = require("greet")
> greet.hello("Luna")
"Hello, Luna!"
```

Tras cambiar un archivo, `:reload` lo ejecuta de nuevo en el siguiente `require`. Un proyecto que construye módulos en C con `build.lua` recibe un aviso: luna no carga objetos compartidos, así que esos módulos no se pueden requerir en el REPL. Ejecuta el código en un programa que los enlace, con `luna run` o `luna test`.

## En una tubería

Cuando su entrada no es una terminal, `luna repl` lee una entrada cada vez y escribe los resultados sin colores, sin edición y sin prompt. Así lo usan los scripts y los agentes:

```sh
printf 'local fs = require("@std.fs")\nfs.is_dir(".")\n' | luna repl
```

```text
true
```

Termina con estado 0, o 1 si la última entrada falló.

Una primera línea que empieza con `#!` se salta. Una expresión cuyo valor es una tarea se espera, y una tarea que nunca termina deja la sesión esperando: asígnala (`t = async.spawn(…)`) para dejarla correr, o da a cada entrada un límite de tiempo con `luna repl --timeout 5`. Lo que una entrada imprime se escribe antes de leer la siguiente.

## Ejecutar código sin archivo

`luna -e` ejecuta el código que le sigue, como `-c` de Python. Los argumentos que siguen están en `arg` y `...`:

```sh
luna -e 'print(1 + 1)'
luna -e 'print(...)' one two
```

`luna -` ejecuta el programa que lee de la entrada estándar:

```sh
echo 'print("from a pipe")' | luna -
```

`luna run -` hace lo mismo, y acepta los flags de `luna run`.

Ambos se ejecutan como `luna run` ejecuta un archivo: los mismos módulos, los mismos códigos de salida, y las tareas de [`@std.async`] se esperan al final. No ejecutan `build.lua`.

## Ejecutar código en una caja

El REPL ejecuta tu código en una caja de [`@std.sandbox`], y tus programas pueden hacer lo mismo. Una caja es un estado de Lua propio, con sus globales, sus módulos y su memoria, y se puede limitar en tiempo y en instrucciones:

```lua
local sandbox = require("@std.sandbox")
local box = assert(sandbox.new({ std = { "json" } }))
local run = assert(box:load("return 1 + 1"))
run() --> 2
box:close()
```

Un límite se comprueba entre instrucciones. Una sola llamada larga a una función de C, como un patrón de Lua que retrocede sin fin, solo se alcanza cuando vuelve.

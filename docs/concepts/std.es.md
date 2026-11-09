---
title: La biblioteca estándar
order: 40
---

# La biblioteca estándar

`@std` es la biblioteca estándar de luna. Tiene módulos para archivos, procesos, texto y formatos de datos, tiempo, red, HTTP, bases de datos, concurrencia, criptografía y programas de línea de comandos. Cargas un módulo con `require("@std.json")`. El alias `std.json` carga la misma tabla, así que ambos nombres funcionan.

Tres decisiones dan forma a la biblioteca, y el resto de esta página las explica.

## Una sola convención de errores

Una función que puede fallar por una razón normal devuelve tres valores: `nil`, un mensaje para las personas y un código para los programas. El código es una cadena corta que nunca cambia de significado. Tu programa decide según el código, y te muestra el mensaje a ti o a la persona que ejecuta el programa:

```lua
local json = require("@std.json")

local value, message, code = json.decode("{")
value --> nil
code --> "invalid"
message --> "json.decode: line 1, column 2: unexpected end of text"
```

Los códigos que devuelven los módulos provienen de una sola lista. Los más comunes son estos:

| Código | Significado |
|---|---|
| `not_found` | Un archivo, un directorio, un programa o un proceso no existe. |
| `exists` | Lo que quisiste crear ya existe. |
| `permission` | El sistema no permite la operación. |
| `invalid` | La entrada está mal formada, por ejemplo un texto JSON o una fecha. |
| `timeout` | Se alcanzó un límite de tiempo. |
| `limit` | La entrada o la salida superó un límite que la función aplica. |
| `closed` | La entrada terminó antes de que la función tuviera lo que necesitaba. |
| `io` | Cualquier otro error del sistema. |

Un argumento incorrecto es un error de tu programa, no una situación que haya que manejar. Una función con un argumento incorrecto, como un número donde debería ir una ruta, lanza un error en la llamada. El error indica la línea del llamador.

Los iteradores siguen la misma regla. Un iterador que no puede devolver `nil` sin terminar su bucle entrega el error como un elemento. Cada módulo indica cómo informan sus iteradores de los errores.

## Cada módulo documenta sus funciones con ejemplos

Cada función de `@std` tiene una entrada de referencia con un ejemplo, y cada ejemplo se ejecuta como una prueba. Las pruebas verifican la documentación además del código: cuando un ejemplo deja de ser cierto, su prueba falla. Lee una entrada en la terminal con `luna doc @std.json.decode`.

## Solo lo que usas entra en un binario

Un binario contiene los módulos estándar que requiere su programa, y ningún otro. Luna los enumera en su informe de compilación, como muestra [Un comando de tareas pendientes](../projects/todo.md). Un módulo trae consigo los módulos de los que depende, así que el informe puede listar más de lo que el programa nombra.

Algunos módulos son mixtos: una API de Lua sobre un núcleo nativo escrito en C. Tú solo ves la API de Lua. El núcleo en C se enlaza cuando un módulo lo necesita, y se compila para cada target.

## Por qué una sola convención

Todos los módulos fallan de la misma manera, así que aprendes la convención una sola vez. La alternativa es que cada módulo invente sus propios errores, con excepciones en algunos sitios y `nil` en otros. Entonces tienes que leer el código fuente de cada módulo para saber qué puede pasar. Con una sola convención, `assert` convierte cualquier fallo en un error cuando no quieres manejarlo, como muestra [Errores](../tour/errors.md).

Consulta también: [Códigos de error](errors.md) para los códigos que imprime luna, y la [biblioteca estándar](../std/index.md) para ver todos los módulos.

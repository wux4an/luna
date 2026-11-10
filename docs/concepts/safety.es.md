---
title: Valores seguros por defecto
order: 70
---

# Valores seguros por defecto

La biblioteca estándar elige el comportamiento seguro cuando no indicas lo contrario. Cada valor por defecto protege contra un fallo común: pérdida de datos, memoria agotada por una entrada hostil o un programa que espera para siempre. Puedes cambiar casi todos con una opción, y cada módulo lo indica en su página. Un cambio en el código es visible, así que el lector ve la decisión.

## Rechazar un borrado sin condición

[`@std.sql`] rechaza borrar o actualizar una tabla completa por accidente. Un borrado necesita una condición, o la llamada explícita `all_rows()` para toda la tabla:

```lua
local sql = require("@std.sql")

local items = sql.table("items", { id = sql.id(), name = sql.text() })
local db = assert(sql.open("sqlite::memory:", { schema = { items } }))
assert(db:sync())
db:delete(items) --> error: sql: delete without a condition
```

## Escribir archivos de una sola vez

`write` de [`@std.fs`] con `atomic = true` escribe un archivo temporal y lo renombra sobre el anterior. Un lector ve el archivo viejo o el reemplazo completo. Nunca ve la mitad del reemplazo, aunque el programa se detenga a mitad de camino.

## Limitar lo que produce la descompresión

[`@std.compress`] deja de descomprimir al llegar a 64 MiB, salvo que pases `max`. Un archivo comprimido pequeño puede expandirse a gigabytes. El límite evita que un archivo así consuma toda la memoria.

## Limitar lo que puede enviar una petición

[`@std.http.server`] lee como máximo 64 KiB de cabeceras de petición, y un cuerpo de petición de como máximo 4 MiB. Define `body_limit` en `server.app` para cambiar el límite del cuerpo.

[`@std.net`] detiene una línea de más de 64 KiB, y devuelve el código `too_long` en lugar de seguir leyendo.

## Detener una expresión regular que retrocede demasiado

Con `match_limit` definido, [`@std.regex`] detiene una coincidencia que necesita demasiado trabajo, y devuelve el código `limit`. Defínelo cuando el patrón se aplica a texto que viene de fuera.

## Esperar una base de datos bloqueada y luego fallar

[`@std.sqlite`] activa las claves foráneas y el registro de escritura anticipada (write-ahead logging), y espera hasta 5 segundos a un bloqueo antes de fallar. Su opción `untrusted` limita lo que puede hacer el SQL. Úsala para SQL o para un archivo de base de datos que venga de otro lugar.

## Verificar los certificados por defecto

[`@std.tls`] verifica cada certificado y cada nombre contra las raíces de confianza del sistema. La opción `insecure = true` omite las comprobaciones, y entonces el programa escribe una advertencia en stderr.

## Ejecutar programas sin una shell

[`@std.process`] ejecuta un programa a partir de una lista de argumentos. Nunca pasa los argumentos por una shell, así que un nombre de archivo con un espacio o un punto y coma no puede ejecutar otro comando. Su opción `timeout` detiene el programa y todos los programas que haya iniciado.

## Mantener los archivos comprimidos dentro de su directorio

[`@std.archive`] se niega a extraer una entrada cuya ruta salga del directorio de destino, mediante `..` o mediante un enlace.

## Por qué los valores por defecto protegen

La alternativa es una API que funciona hasta que la entrada es inusual, y luego falla de una forma que no planeaste. Los valores por defecto de luna fallan pronto y dicen por qué, con un código que puedes comprobar. Relajas un valor por defecto escribiendo una opción, y la opción se queda en el código para el siguiente lector.

Consulta también: [Códigos de error](errors.md) para los códigos que devuelven estos límites, y [La biblioteca estándar](std.md) para la convención que siguen.

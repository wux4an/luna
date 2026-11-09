---
title: Guardar contraseñas y cifrar datos
order: 220
---

# Guardar contraseñas y cifrar datos

Luna tiene la criptografía de su biblioteca estándar en tres módulos: [`@std.password`] guarda contraseñas, [`@std.crypto`] calcula hashes, firma y cifra datos, y [`@std.random`] genera valores que un atacante no puede adivinar. Usa las funciones de esta guía, y nunca escribas tu propio cifrado ni tu propio hash de contraseñas.

## Guardar una contraseña

[`password.hash`] crea un hash Argon2id de una contraseña. Añade una sal aleatoria, así que la misma contraseña da un hash distinto cada vez. Guarda el hash, nunca la contraseña. [`password.verify`] comprueba una contraseña contra el hash guardado:

```lua
local password = require("@std.password")

local stored = assert(password.hash("correct horse battery"))
stored:sub(1, 10) --> "$argon2id$"

password.verify("correct horse battery", stored) --> true
password.verify("wrong guess", stored) --> false
```

Un hash creado por una versión anterior, o con una configuración más débil, debe reemplazarse después de la siguiente verificación correcta. [`password.needs_rehash`] te indica cuándo.

## Calcular hashes de datos

[`crypto.hash`] devuelve el resumen de unos datos como texto hexadecimal en minúsculas. [`crypto.sha256`] hace lo mismo con el algoritmo escrito en su nombre:

```lua
local crypto = require("@std.crypto")

crypto.hash("sha256", "hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
crypto.sha256("hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
```

El resumen de un archivo grande se calcula por partes con [`crypto.hasher`]. Llama a `update` por cada parte, y a `digest` una sola vez. El resumen de las partes es igual al resumen del todo.

## Firmar datos con una clave

[`crypto.hmac`] crea un código de mensaje a partir de una clave secreta. Cualquiera que tenga la clave puede comprobarlo, y nadie más puede crearlo. Compara dos códigos con [`crypto.equal`], que tarda lo mismo tanto si los códigos difieren al principio como al final:

```lua
local crypto = require("@std.crypto")

local key = "not-a-real-key"
local tag = crypto.hmac("sha256", key, "order 42")

crypto.equal(tag, crypto.hmac("sha256", key, "order 42")) --> true
crypto.equal(tag, crypto.hmac("sha256", key, "order 43")) --> false
```

## Cifrar y descifrar datos

[`crypto.chacha20_poly1305`] cifra datos con una clave de 32 bytes. Su función `seal` elige un nonce aleatorio y devuelve los datos cifrados con él. `open` descifra los datos, y falla cuando los datos se modificaron:

```lua
local crypto = require("@std.crypto")

local key = crypto.random(32)
local sealed = crypto.chacha20_poly1305.seal(key, "the plans")

crypto.chacha20_poly1305.open(key, sealed) --> "the plans"
```

Crea la clave una vez, y guárdala en un lugar seguro. Nunca reutilices un nonce con la misma clave: `seal` crea un nonce nuevo cada vez, así que no tienes que gestionarlos.

## Crear tokens aleatorios

[`random.secure`] es un generador respaldado por la fuente de aleatoriedad del sistema. [`crypto.random`] devuelve bytes aleatorios sin procesar, y [`uuid.v4`] devuelve un identificador aleatorio:

```lua
local crypto = require("@std.crypto")
local uuid = require("@std.uuid")

#crypto.random(16) --> 16
#uuid.v4() --> 36
```

Usa estos valores para tokens, claves e identificadores de sesión. Usa [`@std.random`] para los valores de una simulación o de una prueba, donde la misma semilla debe dar los mismos números: [`random.new`] recibe una semilla.

## Mantener las claves fuera del código

Lee una clave del entorno, o de un archivo que no está en el repositorio, con [`env.get`]. No pongas una clave en el código fuente, en una prueba ni en un binario:

```lua no-run
local env = require("@std.env")
local key = assert(env.get("APP_SECRET"), "APP_SECRET is not set")
```

## Qué puede salir mal

- [`password.verify`] devuelve `nil`, un mensaje y un código cuando el texto guardado no es un hash que luna conoce. Trátalo como un fallo, y no aceptes la contraseña.
- `crypto.chacha20_poly1305.open` devuelve `nil` cuando los datos se modificaron o la clave es incorrecta. No uses los datos que no pudo descifrar.
- Una clave de longitud incorrecta lanza un error. Comprueba la longitud de una clave donde la creas.

## Ver también

- [Leer archivos de configuración](settings.md): leer las claves desde la configuración.
- [Servir HTTP](server.md): las cookies y las sesiones de una aplicación web.

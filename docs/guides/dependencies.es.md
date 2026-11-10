---
title: Usar bibliotecas de otros
order: 85
---

# Usar bibliotecas de otros

Un proyecto puede usar una biblioteca Lua de un repositorio git. `luna add` la nombra una vez, `Luna.lock` la fija a bytes exactos, y `luna run`, `luna test`, `luna build`, `luna lint` y `luna lsp` encuentran sus módulos como si fueran tuyos. Luna no necesita el programa git: descarga por HTTPS y compila C con su propio compilador. Esta guía muestra cómo añadir, actualizar y quitar una dependencia.

## Añadir una dependencia

Nombra un repositorio git como en Go, sin esquema:

```sh
luna add github.com/rxi/json.lua
luna add github.com/kikito/inspect.lua
```

```text
+ github.com/rxi/json.lua v0.1.2 (json)
+ github.com/kikito/inspect.lua v3.1.3 (inspect)
```

Luna escribe el requisito en la tabla `[dependencies]` de `Luna.toml`, fija los archivos exactos en `Luna.lock` (súbelos los dos al repositorio) y guarda una copia de los módulos en `.luna/deps/`, que lee el editor. Después `require("json")` funciona.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Un requisito git `v0.1.2` acepta etiquetas nuevas compatibles (`>= 0.1.2, < 0.2.0`). `{ commit = "4f1c0de2" }` fija un commit.

## Cambiar una versión

`luna add nombre@versión` fija un requisito, `@commit` fija un commit y `@latest` actualiza. Nada más se mueve si no lo pides: una versión de `Luna.lock` que aún cumple todos los requisitos se conserva.

```sh
luna add github.com/kikito/inspect.lua@v3.0.0
luna add github.com/rxi/json.lua@latest
```

## Mantener los archivos fieles al código

`luna tidy` lee los módulos que tu código requiere. Añade las dependencias de `Luna.toml` que faltan en `Luna.lock`, quita las que nada requiere, descarga los archivos que faltan y comprueba cada árbol fijado contra su hash. `luna tidy --check` no cambia nada y sale con 1 si algo cambiaría, útil en CI.

```sh
luna tidy
luna tidy --check
```

Un módulo que ninguna dependencia da es el error `E1202`, y luna nunca adivina de dónde viene: indica la fuente con `luna add`.

## C en una dependencia

Una dependencia puede traer código C con su `build.lua`. Luna ejecuta ese script en el sandbox de compilación cuando tu proyecto compila, ejecuta o prueba, compila el C con su propio compilador para cada target y enlaza el módulo solo en los programas que lo requieren. Lo que el script pide (descargar con `build.fetch`, ejecutar un programa) necesita tu permiso, pedido en nombre de la dependencia; `--allow-run=<programa>` o `-A` en `luna build`, `luna run` y `luna test` lo concede. Consulta [Ejecutar código antes de la compilación](build-script.md).

## Sin red y seguro

`--offline`, o `LUNA_OFFLINE=1`, nunca toca la red: un archivo que no está en la caché de luna es el error `E1207`. Las descargas usan solo HTTPS, y un host que sirve otros bytes que los fijados en el lock es el error `E1203`, nunca una actualización.

La caché es privada de su usuario: luna confía en la clave `deps.key` y en los árboles que tiene, así que deben ser tuyos (una clave con permisos de grupo u otros, un enlace o un directorio donde cualquiera pueda escribir es el error `E1215`). Una caché restaurada de un trabajo en el que no confías y compartida con tus builds es una decisión de confiar en ella.

## Véase también

- [Configurar un proyecto](config.md): los demás ajustes de `Luna.toml`.
- [El comando luna](../reference/cli.md): `luna add` y `luna tidy`.
- [Luna.toml](../reference/toml.md): la tabla `[dependencies]`.

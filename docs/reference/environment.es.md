---
title: Variables de entorno
order: 30
---

# Variables de entorno

Luna lee las variables de abajo. Ninguna es obligatoria. Cada fila indica los comandos que la leen.

## Caché

| Variable | La usan | Significado |
|---|---|---|
| `LUNA_CACHE_DIR` | `luna build`, y los comandos que ejecutan LuaLS | El directorio de caché. Tiene prioridad. |
| `XDG_CACHE_HOME` | lo mismo | La base de la caché: la caché es `$XDG_CACHE_HOME/luna`. Se usa cuando `LUNA_CACHE_DIR` no está definida. |
| `HOME` | lo mismo | La base de la caché: la caché es `$HOME/.cache/luna`. Se usa cuando ninguna de las dos anteriores está definida. |
| `LUNA_OFFLINE` | `luna add`, `tidy`, `run`, `test` y `build` | No vacía ni `0`: nunca usa la red. Un archivo fijado que no está en la caché es el error `E1207`. |

La caché guarda el runtime de Lua compilado y los módulos de @std compilados que `luna build` reutiliza. También guarda los archivos que LuaLS necesita para `luna lint`, `luna fmt`, `luna doc` y `luna lsp`. Cuando ninguna de las tres variables está definida, estos comandos se detienen con un mensaje que nombra `LUNA_CACHE_DIR` y `HOME`.

## Idioma

| Variable | La usan | Significado |
|---|---|---|
| `LUNA_LANG` | todos los comandos | El idioma de los mensajes y la ayuda: `en`, `es`, `pt`, `fr`, `it`, `ro` o `ca`. |
| `LC_ALL`, `LC_MESSAGES`, `LANG` | todos los comandos | El idioma cuando `LUNA_LANG` no está definida. Decide la primera que esté definida y no vacía. |

Por ejemplo, `LUNA_LANG=es luna --help` imprime la ayuda en español. El código no se traduce: los nombres de los comandos, las opciones y los códigos de error son los mismos en todos los idiomas.

## Comprobaciones

| Variable | La usan | Significado |
|---|---|---|
| `LUNA_LINT` | `luna build`, `luna run`, `luna test` | `off`, `0`, `false` o `no` desactiva las comprobaciones del linter en estos comandos: el rechazo de una compilación y la ayuda tras un fallo. `luna lint` sigue funcionando. |

## Registros

| Variable | La usa | Significado |
|---|---|---|
| `LUNA_LOG` | [`@std.log`] | El nivel más bajo y los niveles de los módulos con nombre: `LUNA_LOG=debug,db=warn`. Los niveles son `trace`, `debug`, `info`, `warn`, `error` y `off`. |
| `LUNA_LOG_FORMAT` | [`@std.log`] | `text` (por defecto) o `json`. |

Estas variables prevalecen sobre las opciones que el programa pasa a [`@std.log`]. Un programa puede definirlas solo para sí mismo, así que quien lo ejecuta siempre puede ver más.

## Colores de la terminal

| Variable | Significado |
|---|---|
| `NO_COLOR` | No vacía: sin colores. Consulta [no-color.org](https://no-color.org). |
| `FORCE_COLOR` | No vacía: colores aunque la salida no sea una terminal. `0` a `3` eligen la profundidad: ninguno, 16, 256 o 16 millones de colores. |
| `COLORTERM` | `truecolor` o `24bit`: 16 millones de colores. |
| `TERM` | `*-256color` da 256 colores. `dumb` no da ninguno. |
| `COLORFGBG` | El color de fondo, cuando la terminal no lo informa. |
| `COLUMNS` | El ancho de la ayuda, cuando la salida no es una terminal. |

## Compilar luna

| Variable | La usa | Significado |
|---|---|---|
| `LUNA_JOBS` | `xmake` | El número de trabajos en paralelo dentro del contenedor Docker que compila luna. Por defecto, `2`. |

## Definidas por luna

Luna define `LUNA_TRACE` para su modo `--watch`, y la elimina antes de ejecutar un programa. No la definas tú.

## Lo que luna no lee

Luna nunca ejecuta un programa que encuentra en `PATH`. `luna build`, `luna lint` y `luna fmt` usan las herramientas que vienen con luna. Un programa puede encontrar y ejecutar programas de `PATH` con [`@std.process`].

## Ver también

- [El comando luna](cli.md): las opciones de cada comando.
- [Luna.toml](toml.md): las configuraciones que un proyecto guarda en su propio archivo.

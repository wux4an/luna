---
title: Luna.toml
order: 20
---

# Luna.toml

`Luna.toml` marca un proyecto. Luna lo lee del directorio más cercano que lo contenga, primero el directorio actual y después cada directorio superior. El archivo tiene siete tablas: `[package]`, `[build]`, `[test]`, `[tasks]`, `[lint]`, `[fmt]` y `[doc]`. Cada tabla y cada clave son opcionales, salvo `[package]`, su `name` y su `version`. Las tablas y las claves desconocidas son errores.

Un archivo completo con los valores por defecto escritos:

```toml
[package]
name = "greeter"
version = "0.1.0"
description = "Greets people."

[build]
entry = "src/main.lua"
output = "dist"
optimize = "speed"
targets = ["linux/amd64"]
allow = []

[test]
paths = ["tests", "src"]
timeout = 60
jobs = 0
```

## `[package]`

El paquete es obligatorio. Su nombre es el del proyecto y el del binario.

| Clave | Tipo | Por defecto | Significado |
|---|---|---|---|
| `name` | cadena | obligatorio | El nombre del paquete: `[a-z][a-z0-9_-]*`, como máximo 64 caracteres. |
| `version` | cadena | obligatorio | `MAJOR.MINOR.PATCH`, como `0.1.0`, con un sufijo `-` o `+` opcional. |
| `description` | cadena | ninguna | Una frase sobre el proyecto. |
| `modules` | cadena | `"src"` | Dónde están los módulos de un proyecto biblioteca, para los proyectos que dependen de él. |

## `[build]`

Configuración de `luna build` en modo proyecto. Las opciones de `luna build` la sustituyen.

| Clave | Tipo | Por defecto | Significado |
|---|---|---|---|
| `entry` | ruta o `false` | `src/main.lua` | El script de entrada del programa. `false` significa que no hay programa: solo corre el script de compilación. |
| `output` | ruta | `dist` | El directorio de los binarios. |
| `optimize` | `speed`, `size` o `debug` | `speed` | Para qué se optimiza el binario. Consulta [Targets y modos de optimización](targets.md). |
| `targets` | lista de cadenas | `[]` | Los targets para los que compilar, como `"linux/arm64"`. Una lista vacía significa esta máquina. |
| `script` | ruta o `false` | `build.lua` | El script de compilación, que corre antes de la compilación. `false` no corre ninguno. Consulta [Ejecutar código antes de la compilación](../guides/build-script.md). |
| `allow` | lista de cadenas | `[]` | Permisos que el script tiene sin preguntar: `net`, `run:<nombre>`, `env:<NOMBRE>` y `read:<ruta>`. |

Una ruta es relativa al proyecto y no puede contener componentes `.` ni `..`.

## `[test]`

Configuración de `luna test`.

| Clave | Tipo | Por defecto | Significado |
|---|---|---|---|
| `paths` | lista de rutas | `["tests", "src"]` | Dónde busca `luna test` los archivos de prueba. |
| `timeout` | número entero de segundos | `60` | El límite de tiempo de cada archivo de prueba. `0` significa sin límite. |
| `jobs` | número entero | `0` | Los archivos de prueba que se ejecutan a la vez. `0` significa uno por núcleo. |

## `[tasks]`

Los trabajos del proyecto, que ejecuta `luna task`. Cada tarea es una tabla con el nombre de su clave: `[tasks.gen]`. Consulta [Ejecutar las tareas de un proyecto](../guides/project-tasks.md).

| Clave | Tipo | Por defecto | Significado |
|---|---|---|---|
| `desc` | cadena | ninguna | Una línea que `luna task` muestra en su lista. |
| `script` | ruta | ninguna | Un archivo Lua, que se ejecuta como `luna run <archivo>` desde la raíz del proyecto. |
| `luna` | lista de cadenas | ninguna | Los argumentos del propio luna: `["test", "--filter", "fs"]` ejecuta `luna test --filter fs`. No puede estar vacío. |
| `depends` | lista de nombres | ninguna | Las tareas que se ejecutan antes de esta, en el orden escrito. |
| `env` | tabla de cadenas | ninguna | Variables que se agregan al entorno de la tarea. |

```toml
[tasks.check]
desc = "Todo lo que hay que ejecutar antes de un commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

- Un nombre cumple `[a-z0-9][a-z0-9_:-]*` y tiene como máximo 64 caracteres.
- Una tarea tiene como máximo una de las claves `script` y `luna`. Una tarea sin ninguna es un grupo y necesita `depends`.
- Cada nombre de `depends` es una tarea, y ninguna cadena de `depends` vuelve a su propia tarea.
- La ruta de `script` es relativa al proyecto y sigue las reglas de las rutas de arriba. El archivo puede faltar cuando se carga `Luna.toml`: `luna task` lo comprueba cuando la tarea está a punto de ejecutarse.
- Luna comprueba `[tasks]` cada vez que carga `Luna.toml`, para cualquier comando.

## `[dependencies]`

Las bibliotecas que usa el proyecto (véase [Usar bibliotecas de otros](../guides/dependencies.md)). Una clave es el nombre de una dependencia: `<host>/<ruta>`, la ruta de un repositorio git. Un valor es una cadena de requisito, o una tabla con exactamente una de `version` y `commit`. luna add escribe esta tabla, ordenada, y conserva los comentarios de sus líneas; lo demás del archivo queda como está. `Luna.lock` fija los archivos exactos.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Un requisito git `v1.2.0` significa `>= 1.2.0, < 2.0.0` (`0.x`: por debajo de la siguiente menor). Un nombre incorrecto es `E1201`, un valor incorrecto `E0603`.

## `[lint]`

Configuración de `luna lint`, y de las comprobaciones que `luna build`, `luna run` y `luna test` hacen con él.

| Clave | Tipo | Por defecto | Significado |
|---|---|---|---|
| `enabled` | booleano | `true` | `false` desactiva las comprobaciones que hacen `luna build`, `luna run` y `luna test`. `luna lint` sigue funcionando. |
| `exclude` | lista de cadenas | `[]` | Patrones glob de los archivos que el linter omite. |
| `globals` | lista de cadenas | `[]` | Nombres globales que están definidos, por ejemplo `"love"`. |
| `levels` | tabla | `{}` | El nivel de cada lint, por código, por nombre o por grupo. Ver abajo. |

Los niveles son `"allow"`, `"warn"` o `"deny"`. Un grupo es uno de `correctness`, `suspicious`, `style`, `complexity`, `perf`, `pedantic`, `annotations` y `doc`. Un código o un nombre es un solo lint, por ejemplo `L3005` o `redundant-return`:

```toml
[lint.levels]
pedantic = "warn"
L3005 = "allow"
```

La línea de comandos cambia estos niveles para una sola ejecución: `-W`, `-A` y `-D`, en [Revisa tu código con el linter](../guides/lint.md).

## `[fmt]`

Configuración de `luna fmt`. Cada clave es una opción del formateador, con su nombre. Por defecto se usa el estilo de luna: dos espacios, líneas de 120 columnas y comillas dobles. `exclude` es una lista de patrones glob de los archivos que `luna fmt` omite. `sort_requires` (`true` o `false`, por defecto `true`) ordena el bloque inicial de líneas `local x = require("module")` por módulo.

| Opción | Valores | Por defecto |
|---|---|---|
| `indent_style` | `space`, `tab` | `space` |
| `indent_size` | un número entero, de 1 a 10000 | `2` |
| `tab_width` | un número entero, de 1 a 10000 | `2` |
| `continuation_indent` | un número entero, de 1 a 10000 | `2` |
| `max_line_length` | un número entero, de 1 a 10000 | `120` |
| `quote_style` | `double`, `single`, `none` | `double` |
| `end_of_line` | `lf`, `crlf`, `cr`, `auto` | `lf` |
| `detect_end_of_line` | `true`, `false` | `false` |
| `insert_final_newline` | `true`, `false` | `true` |
| `table_separator_style` | `comma`, `semicolon` | `comma` |
| `trailing_table_separator` | `always`, `never`, `smart`, `keep` | `smart` |
| `call_arg_parentheses` | `always`, `keep`, `remove`, `remove_string_only`, `remove_table_only` | `always` |
| `break_table_list` | `smart`, `never`, `lazy` | `smart` |
| `remove_call_expression_list_finish_comma` | `true`, `false` | `true` |
| `space_around_table_field_list` | `true`, `false` | `true` |
| `space_before_function_open_parenthesis` | `true`, `false` | `false` |
| `space_before_function_call_open_parenthesis` | `true`, `false` | `false` |
| `space_before_closure_open_parenthesis` | `true`, `false` | `false` |
| `space_inside_function_call_parentheses` | `true`, `false` | `false` |
| `space_inside_function_param_list_parentheses` | `true`, `false` | `false` |
| `space_inside_square_brackets` | `true`, `false` | `false` |
| `space_around_table_append_operator` | `true`, `false` | `false` |
| `space_around_math_operator` | `true`, `false`, `no_space_asym` | `true` |
| `space_around_concat_operator` | `always`, `none`, `no_space_asym` | `always` |
| `space_around_logical_operator` | `true`, `false` | `true` |
| `space_after_comma` | `true`, `false` | `true` |
| `space_after_comma_in_for_statement` | `true`, `false` | `true` |
| `space_before_inline_comment` | `keep` o un número de espacios | `1` |
| `space_after_comment_dash` | `true`, `false` | `false` |
| `align_continuous_assign_statement` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_rect_table_field` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_inline_comment` | `true`, `false` | `false` |
| `align_function_params` | `true`, `false` | `false` |
| `align_call_args` | `true`, `false` | `false` |
| `align_array_table` | `true`, `false`, `contain_curly` | `false` |
| `align_if_branch` | `true`, `false` | `false` |
| `line_space_after_function_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `fixed(2)` |
| `line_space_around_block` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `fixed(1)` |
| `line_space_after_local_or_assign_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_if_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_for_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_while_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_do_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_repeat_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_expression_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_comment` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `end_statement_with_semicolon` | `keep`, `always`, `never`, `replace_with_newline`, `same_line` | `never` |
| `remove_leading_zero_in_float` | `true`, `false` | `false` |
| `keep_indents_on_empty_lines` | `true`, `false` | `false` |
| `auto_collapse_lines` | `true`, `false` | `false` |

Por ejemplo, para usar tabuladores y 100 columnas:

```toml
[fmt]
indent_style = "tab"
max_line_length = 100
```

Consulta [Formatea tu código](../guides/format.md) para ver cómo se aplican las opciones.

## `[doc]`

Configuración de `luna doc`: el sitio que genera y adónde enlazan sus nombres.

| Clave | Tipo | Por defecto | Significado |
|---|---|---|---|
| `output` | ruta | `dist/doc` | El directorio del sitio. |
| `title` | cadena | el nombre del paquete | El título del sitio. |
| `logo` | ruta | ninguna | Una imagen en la barra superior. También es el icono, salvo que se defina `favicon`. |
| `favicon` | ruta | ninguna | El icono del sitio. |
| `accent` | `#rrggbb` | ninguno | El color de acento. Los colores claro y oscuro se derivan de él. |
| `theme` | tabla | ninguna | Los colores del sitio, por nombre: consulta [`[doc.theme]`](#doctheme). |
| `css` | ruta | ninguna | Una hoja de estilos que se añade después de la de luna. |
| `fonts` | `luna` o `system` | `luna` | Las fuentes del sitio. |
| `guides` | ruta | `docs` | El directorio de las páginas de guías. |
| `source` | cadena | ninguna | Una URL con `{path}` y `{line}` para los enlaces de "source". |
| `std_url` | cadena | ninguna | Dónde enlazan los nombres de @std. |
| `language` | `en`, `es`, `pt`, `fr`, `it`, `ro` o `ca` | `en` | El idioma de la interfaz del sitio y de las guías. Las traducciones de las guías (`name.es.md`) se generan bajo `es/`: consulta [Traduce las guías](../guides/document.md#traducir-las-guías). También es el idioma de los títulos que `luna doc` añade en la terminal y en Markdown (`## Funciones`). |
| `exclude` | lista de cadenas | `[]` | Los módulos que el sitio omite. |
| `private` | booleano | `false` | `true` documenta también los elementos privados. |
| `links` | tabla de URL | `{}` | Los sitios de otros proyectos, por nombre: `links = { penlight = "https://example.com/penlight/" }`. |
| `examples` | lista de rutas | `["examples", "tests"]` | Dónde busca `luna doc` las llamadas de cada función. |

Consulta [Documenta tu código](../guides/document.md).

### `[doc.theme]`

Los colores del sitio. `[doc.theme]` define el tema claro y `[doc.theme.dark]` el oscuro. Cada valor es un color como `#rgb`, `#rrggbb` o `#rrggbbaa`. Un nombre que se omite conserva el color de luna:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"
text = "#333333"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
text = "#f8f8f2"
keyword = "#bd93f9"
string = "#f1fa8c"
```

| Nombre | Qué colorea |
|---|---|
| `background` | La página. |
| `text` | El texto. |
| `muted` | El texto secundario: las páginas de la barra lateral, las etiquetas. |
| `border` | Las líneas y los bordes de las cajas. |
| `accent` | Los títulos y las firmas. |
| `accent_hover` | El acento bajo el puntero. |
| `link` | Todos los enlaces, y la página actual de la barra lateral. |
| `link_hover` | Un enlace bajo el puntero. |
| `sidebar` | La barra lateral. |
| `sidebar_hover` | Una página de la barra lateral bajo el puntero. |
| `card` | Las cajas de funciones y tablas. |
| `code` | Los bloques de código. |
| `inline_code` | El código dentro de una frase. |
| `scrollbar` | Las barras de desplazamiento. |
| `keyword` | Las palabras clave en el código (`local`, `function`, `if`). |
| `string` | Las cadenas en el código. |
| `comment` | Los comentarios en el código. |
| `number` | Los números, `true`, `false` y `nil` en el código. |
| `function` | Los nombres de función en el código, los comandos en código de shell, las claves en TOML. |
| `type` | Los tipos en las firmas y en el código. |
| `operator` | Los operadores en el código. |
| `annotation` | Las etiquetas `---@` en los comentarios de Lua. |

El cambio del lector entre claro y oscuro sigue funcionando: elige uno de los dos temas.

## Errores en Luna.toml

Luna comprueba el archivo completo antes de ejecutar un comando. Cada problema es un error con un código:

| Código | Problema | Mensaje de ejemplo |
|---|---|---|
| `E0601` | El archivo no es TOML válido. | `error[E0601]: missing right-bracket` |
| `E0602` | Una tabla o una clave es desconocida. | `error[E0602]: Luna.toml: build.foo: unknown key` |
| `E0603` | Un valor tiene el tipo equivocado o está fuera de rango. | `error[E0603]: Luna.toml: build.optimize: must be speed, size or debug` |
| `E0604` | El nombre del paquete no cumple el patrón. | `error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)` |
| `E0605` | La versión no es `MAJOR.MINOR.PATCH`. | `error[E0605]: Luna.toml: package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)` |
| `E0606` | Una ruta sale del proyecto o no está limpia. | `error[E0606]: Luna.toml: build.entry: must be a relative path inside the project, without . or .. components` |
| `E1002` | Las tareas dependen unas de otras en círculo. | `error[E1002]: Luna.toml: tasks.a.depends: dependency cycle: a → b → a` |
| `E1003` | `depends` nombra una tarea que no existe. | `error[E1003]: Luna.toml: tasks.check.depends: tset is not a task` |
| `E1005` | Una tarea tiene `script` y `luna` a la vez. | `error[E1005]: Luna.toml: tasks.r: script and luna cannot both be set` |
| `E1006` | Una tarea no tiene nada que ejecutar ni `depends`. | `error[E1006]: Luna.toml: tasks.check: has nothing to run: set script, luna or depends` |
| `E1008` | El nombre de una tarea no cumple el patrón. | `error[E1008]: Luna.toml: tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)` |

Los mensajes de arriba se copiaron de ejecuciones de luna. Una tabla `[package]` que falta da `error[E0603]: Luna.toml: package: required table`.

## Ver también

- [El comando luna](cli.md): las opciones que sustituyen estas configuraciones.
- [Variables de entorno](environment.md): configuraciones que no pertenecen a un proyecto.

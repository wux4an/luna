---
title: Documentar tu código
order: 60
---

# Documentar tu código

`luna doc` construye un sitio de documentación a partir de los comentarios de tu código Lua. Un comentario sobre una función documenta esa función, y cada ejemplo de un comentario se ejecuta como una prueba. Esta guía muestra cómo escribir los comentarios, revisar los ejemplos y publicar el sitio.

## Escribir un comentario de documentación

Un comentario de documentación empieza con `---` y va justo encima de la función o de la tabla que describe. Su primera oración es el resumen que aparece en las listas. Las líneas `---@param` y `---@return` dan los tipos de los valores. Un ejemplo es un bloque `lua` dentro del comentario:

```lua no-run
local greet = {}

--- Un saludo para `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
  return ("Hello, %s!"):format(name)
end

return greet
```

El ejemplo del comentario es una prueba. Muestra el valor que devuelve la función, y `luna test` lo comprueba.

## Leer un nombre en la terminal

Dale a `luna doc` un nombre para imprimir su documentación en la terminal. Para `greet.hello`, imprime la firma de la función, su resumen, y sus parámetros y valores devueltos:

```sh
luna doc greet.hello
```

Un nombre se busca primero en los módulos del proyecto, y después en `@std`. Los nombres de `@std` se escriben con el prefijo, como en el código: `luna doc @std.fs.read`. Un nombre necesita un proyecto, es decir, un `Luna.toml` en el directorio o encima de él. Fuera de un proyecto, `luna doc greet.hello` se detiene al momento con el error `E0715`. Los nombres de `@std` funcionan en cualquier lugar.

## Documentar archivos

Dale a `luna doc` la ruta de uno o más archivos Lua para documentar esos archivos, dentro de un proyecto o no:

```sh
luna doc ./hello.lua
luna doc a.lua b.lua
```

La terminal muestra cada módulo de los archivos con cada elemento completo. Un argumento es un archivo cuando existe, o cuando termina en `.lua`. Un archivo `.lua` que no existe es el error `E0716`. Archivos y un nombre juntos son el error `E0717`.

Las demás opciones también funcionan con los archivos. `-o dir` y `--serve` hacen un sitio solo con esos archivos. `--check` ejecuta sus ejemplos y revisa su documentación. `--coverage` y `--format` usan solo esos archivos.

```sh
luna doc ./hello.lua -o site
luna doc ./hello.lua --check
```

## Leer la documentación de luna y de @std

`luna doc @std` lista los módulos de la biblioteca estándar en la terminal, cada uno con su resumen, y `luna doc @std.fs.read` muestra un nombre. Ambos funcionan en cualquier lugar. `@std` nunca escribe un sitio: `-o` y `--serve` con él se detienen con el error `E0718`. `--format md|json`, `--check` y `--coverage` funcionan con `@std`; `--format` escribe en la salida estándar.

Para leer toda la documentación de luna, sus guías y la referencia de `@std`, como sitio, ejecuta:

```sh
luna --tour
```

Sirve el sitio que la compilación de luna instaló junto al binario, en `localhost`, desde el puerto 4242 (o el siguiente libre), hasta que pulses Ctrl-C.

El sitio de un proyecto enlaza los nombres de `@std` solo cuando `[doc] std_url` indica dónde está su referencia. Sin eso, son código simple.

## Revisar los ejemplos

`luna doc --check` ejecuta los ejemplos de la documentación, igual que `luna test`. No escribe nada. Un ejemplo que falla es un error, con el código `L8002`:

```sh
luna doc --check
```

```text
src/greet.lua (0.08 s)
  ✓ doc: greet.hello (block 1)

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Buscar los nombres sin documentación

`luna doc --coverage` muestra la proporción de cada módulo que tiene documentación y ejemplos:

```sh
luna doc --coverage
```

```text
module  documented  with examples
greet   1/2  50%    1/1 100%
messy   0/1   0%    —
typo    0/1   0%    —
total   1/4  25%    1/1 100%
```

Los lints de `doc` revisan también los comentarios. Por ejemplo, `broken-doc-link` informa un enlace a un nombre que no existe. Ver [Códigos de error y de lint](../reference/codes.md).

## Construir el sitio

Ejecuta `luna doc` sin nombre. Escribe el sitio en `dist/doc`, que es la `output` de `[doc]`:

```sh
luna doc
```

```text
luna doc: 32 page(s) in dist/doc
```

Abre `dist/doc/index.html` en un navegador. El sitio es un directorio de archivos estáticos. Copia el directorio a cualquier servidor web para publicarla.

Para ver los cambios mientras editas, ejecuta `luna doc --serve`. Sirve el sitio en `localhost`, lo reconstruye en cada cambio y recarga el navegador.

## Añadir guías

Cada archivo Markdown de `docs` es una página del sitio. Una guía empieza con un front matter que da su título y su lugar en la barra lateral:

```md
---
title: Your first project
order: 30
---
```

El directorio `docs` es el predeterminado. Define `guides` en `[doc]` para usar otro directorio. Para enlazar un elemento del código, pon su nombre entre corchetes y en código, como en ``[`greet.hello`]``.

## Traducir las guías

Escribe una traducción como un archivo Markdown junto al original. Añade el idioma al nombre, antes de `.md`: `docs/start/hello.md` en español es `docs/start/hello.es.md`, y la portada `docs/index.md` es `docs/index.es.md`. No hay que configurar nada.

```text
docs/
  index.md
  index.es.md
  start/
    hello.md
    hello.es.md
```

Los idiomas son los valores que toma `language` en `[doc]`: `en`, `es`, `pt`, `fr`, `it`, `ro` y `ca`. Un nombre como `v1.2.md` es una guía normal, porque `2` no es un idioma.

`luna doc` construye el sitio una vez por cada idioma que encuentra. El idioma de las guías (`language`, `en` por defecto) está en la raíz del sitio. Cada otro idioma tiene un directorio propio: `es/index.html`, `es/guide.start.hello.html`, `es/std.fs.html`. En cada idioma:

- El texto del sitio (Buscar, Parámetros, Devuelve) está en ese idioma.
- Una guía es su traducción cuando existe. Si no, es el original, con una nota que indica que aún no está traducida.
- Las páginas de módulos y tipos son las mismas. Los comentarios de documentación no se traducen.
- Cada guía tiene el título y el `order` de su propio front matter.
- Un enlace a otra guía, como `[next](next.md)`, va a la página del mismo idioma.
- La búsqueda, el índice y las copias en Markdown son los de ese idioma.

Cuando el sitio tiene más de un idioma, la barra superior tiene un menú para cambiar de idioma. Cada entrada es un enlace a la misma página.

Una traducción es una guía, y su código puede diferir del original. `luna test` y `luna doc --check` ejecutan sus ejemplos como pruebas propias, y revisan sus bloques `no-run`.

Una traducción necesita su original. Si `docs/start/hello.md` no existe, `docs/start/hello.es.md` es un error, `E0714`, que nombra el archivo. Una traducción al idioma de las guías también es un error.

## Definir los ajustes del sitio

La tabla `[doc]` de `Luna.toml` define el título, el logotipo, el color de acento y los enlaces a los archivos fuente. Ver [Luna.toml](../reference/toml.md).

## Cambiar los colores

Define los colores del sitio en `[doc.theme]`, y los de su tema oscuro en `[doc.theme.dark]`. Cada nombre es opcional:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
keyword = "#bd93f9"
```

Vuelve a construir el sitio para verlos. Cada nombre que acepta el tema está en [`[doc.theme]`](../reference/toml.md#doctheme).

## Qué puede salir mal

- Un ejemplo que falla detiene `luna doc --check` con código de salida `1`. Lee el mensaje: nombra la línea del comentario.
- Una traducción sin su original detiene `luna doc`, `luna doc --check` y `luna test` con `E0714`. Escribe el original, o renombra el archivo.
- Un nombre privado, como `_helper` o uno marcado con `---@private`, se deja fuera del sitio. Usa `--private` para incluirlo.

## Ver también

- [Organizar y filtrar pruebas](tests.md): las pruebas que ejecuta `luna test`, con los ejemplos.
- [Configurar un proyecto](config.md): los ajustes de `[doc]` en `Luna.toml`.

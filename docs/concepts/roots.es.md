---
title: Proyectos y raíces
order: 30
---

# Proyectos y raíces

Un proyecto es un directorio con un archivo `Luna.toml`. Su raíz es el directorio más cercano que contiene ese archivo, buscando hacia arriba desde el directorio del punto de entrada. Si no existe ese archivo por encima del punto de entrada, la raíz es el directorio del propio punto de entrada.

La raíz decide tres cosas: dónde busca luna tus módulos, qué configuración se aplica y cómo aparecen los nombres de archivo en los mensajes.

## Encontrar la raíz

Luna encuentra la raíz a partir del punto de entrada, no a partir de tu directorio de trabajo. Así, `luna run` da el mismo resultado desde la raíz del proyecto y desde cualquier directorio dentro de él. En un proyecto creado con `luna init`, el punto de entrada es `src/main.lua`. Este es un error en `src/greet.lua`, ejecutado desde la raíz:

```sh
luna run
```

```text
error[E0299]: no name given
  --> src/greet.lua:4
   |
 4 |   error("no name given")
   |   ^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: `luna --explain E0299`
stack traceback:
	[C]: in function 'error'
	src/greet.lua:4: in function 'hello'
	src/main.lua:2: in main chunk
```

Ejecútalo desde `src` con `cd src && luna run`, y el mensaje nombra el mismo archivo: `src/greet.lua:4`.

## Encontrar módulos

`luna run` busca un módulo en dos lugares: el directorio del punto de entrada y su directorio `lib/`. Un nombre con un punto es una ruta de directorios, así que `require("util.text")` carga `util/text.lua`. Las rutas de búsqueda salen del punto de entrada, no de tu directorio de trabajo.

`luna test` añade el directorio del punto de entrada a la ruta de búsqueda de cada archivo de pruebas. Por eso una prueba en `tests/` puede hacer `require("greet")` y cargar `src/greet.lua`.

## Por qué los nombres de archivo son relativos a la raíz

Un mensaje nombra un archivo como `src/greet.lua`, relativo a la raíz, y no con una ruta absoluta. Dos cosas dependen de eso:

- El mismo texto de error aparece desde cualquier directorio. Tu editor, tu terminal y un trabajo de integración continua ven el mismo mensaje.
- `luna build` escribe los nombres de archivo dentro del binario. Como los nombres son relativos a la raíz, dos copias de un mismo proyecto en directorios distintos producen los mismos bytes. [Un solo binario](binary.md) explica por qué esto importa.

La alternativa es la ruta completa que da el sistema operativo. Es más exacta, pero cambia según el directorio donde esté el proyecto.

## Configuración

Luna lee la configuración del `Luna.toml` de la raíz. Cada sección de ese archivo tiene su propia entrada en la [referencia](../reference/toml.md).

Consulta también: [Tu primer proyecto](../start/project.md) para los archivos que escribe `luna init`.

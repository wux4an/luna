---
title: Ejecutar y compilar
order: 20
---

# Ejecutar y compilar

`luna run` y un binario de `luna build` ejecutan tu programa sobre el mismo runtime de Lua 5.1. El runtime es un solo archivo de C, `src/runtime/runtime.c`, que usan ambas vías. Llena `arg`, imprime un traceback cuando el programa falla y fija el código de salida, igual que el programa estándar `lua`. Como ambas vías comparten el runtime, un programa se comporta igual en cada una.

Lo que cambia es de dónde vienen los módulos y cómo se ven los errores.

- **`luna run`** encuentra los módulos en disco, en el directorio del script y en su directorio `lib/`. También muestra los códigos de error de luna y la línea de código, como muestra [Tu primer programa](../start/hello.md).
- **Un binario** tiene sus módulos dentro. Nunca lee un módulo del disco. Imprime el mensaje de Lua y el traceback, sin el marco de código de luna. Un programa que falla de las dos maneras muestra:

  ```text
  luna run:  error[E0204]: attempt to call field 'raed' (a nil value)
  binary:    typo: typo.lua:2: attempt to call field 'raed' (a nil value)
  ```

## Qué hace luna build

`luna build` crea el binario en estos pasos:

1. Compila el script a bytecode de Lua, dentro de luna.
2. Encuentra las llamadas `require` en el bytecode, no en el texto. Un comentario o una cadena no pueden añadir un módulo. Sigue cada módulo de la misma manera, así que entra cada módulo que necesita el programa.
3. Compila la máquina virtual de Lua y el runtime para el target, una sola vez. Guarda el resultado en una caché. La caché es `LUNA_CACHE_DIR`, o `$XDG_CACHE_HOME/luna`, o `~/.cache/luna`.
4. Escribe un archivo de C que contiene el bytecode y una tabla de módulos. El archivo de C no tiene código propio.
5. Enlaza el runtime de la caché, el archivo de C y los módulos nativos de `@std` que usa el programa.

El binario arranca sin analizar el código fuente. Su bytecode está listo para ejecutarse.

## Por qué el binario es pequeño

Un binario contiene la máquina virtual, el runtime, el bytecode y solo los módulos de `@std` que el programa requiere. La biblioteca C se enlaza de forma estática, así que el binario no necesita un intérprete ni una biblioteca compartida. El mismo proyecto da estos tamaños:

| Modo | Tamaño en bytes | Úsalo cuando |
|---|---|---|
| `-O speed` (el valor por defecto) | 272,152 | quieres el código más rápido |
| `-O size` | 235,192 | distribuyes por un enlace lento |
| `-O debug` | 1,174,992 | depuras el propio binario |

Los tamaños salen de un proyecto con un `print` y un módulo. Un programa que usa más módulos de `@std` es más grande. El informe de compilación enumera los módulos que incluye.

## La contrapartida

Luna podría copiar el código fuente dentro del binario y analizarlo al arrancar, como hacen muchas herramientas. Pero luna lo compila, así que el arranque hace menos trabajo, y el binario nunca depende de que exista un archivo fuente. El costo es que compilar necesita luna. El binario por sí solo basta para ejecutar el programa.

Consulta también: [Proyectos y raíces](roots.md) para saber cómo se encuentran los módulos, y [Targets](targets.md) para las targets.

---
title: Hacer un binario más pequeño
order: 90
---

# Hacer un binario más pequeño

Un binario contiene el runtime de Lua, los módulos que el programa carga y los módulos de `@std` que requiere. Esta guía muestra cómo hacer el binario más pequeño, y qué lo hace más grande.

## Optimizar para el tamaño

Pasa `-O size` a `luna build`. Optimiza el código C para el tamaño y quita el código que el binario no usa:

```sh
luna build app.lua -O size
```

El valor por defecto, `-O speed`, genera un binario que corre más rápido y es un poco más grande. `-O debug` conserva todo, y es el más grande. Consulta [Destinos y modos de optimización](../reference/targets.md).

## Comparar los tamaños

Estos tamaños salen de esta versión de luna, compilada para `linux/amd64`. Un programa que imprime una línea, y programas que requieren un módulo de `@std`:

| Programa | `-O speed` | `-O size` |
|---|---|---|
| `print("hello")` | 271,672 bytes | 234,712 bytes |
| requires `@std.json` | 308,312 bytes | 266,296 bytes |
| requires `@std.markdown` | 783,672 bytes | 694,808 bytes |
| requires `@std.regex` | 973,240 bytes | 796,856 bytes |

Los tamaños cambian entre versiones de luna. Mide tu propio programa con `ls -l` después de cada compilación.

## Requerir solo lo que usas

Luna enlaza un módulo estándar solo cuando el programa lo requiere con un nombre literal, como `require("@std.regex")`. Un módulo que el programa nunca requiere no añade nada al binario. Un módulo con una biblioteca grande, como [`@std.regex`] o [`@std.markdown`], es el que más añade. Si solo necesitas una función, considera un módulo con menos código.

## Mantener fuera la información de depuración

`-O speed` y `-O size` quitan los símbolos y las funciones no usadas. Los números de línea del código Lua se conservan, así que un traceback sigue mostrando las líneas. Usa `-O debug` solo cuando necesites la información de depuración del código C.

## Qué puede salir mal

- `-O size` no hace un binario más rápido. Usa `-O speed` cuando el programa hace mucho trabajo, y mide los dos.
- Un módulo que el programa requiere mediante una variable no lo encuentra `luna build`, así que no se enlaza. Usa un nombre literal en `require`.

## Ver también

- [Destinos y modos de optimización](../reference/targets.md): lo que cambia cada modo.
- [Incluir archivos dentro del binario](embed.md): los archivos que entran en un binario.

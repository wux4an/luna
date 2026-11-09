---
title: Texto y bytes
order: 30
---

# Texto y bytes

Estos módulos trabajan con los caracteres y los bytes de una cadena. Un texto es una cadena en UTF-8, y los bytes son datos binarios dentro de una cadena. Lua 5.1 cuenta bytes, así que los módulos de aquí cuentan caracteres donde importa.

| Módulo | Para qué sirve |
|---|---|
| [`@std.text`] | Recorta, divide, rellena, ajusta y cambia las mayúsculas del texto. |
| [`@std.fmt`] | Formatea números, tamaños, tablas y formas plurales para personas. |
| [`@std.utf8`] | Texto UTF-8: caracteres, longitudes, mayúsculas, normalización y anchura. |
| [`@std.encoding`] | Base64, base32, base58, hexadecimal, percent y otras codificaciones de bytes. |
| [`@std.bytes`] | Datos binarios: construye, lee, divide y empaqueta bytes. |
| [`@std.bit`] | Operaciones de bits sobre enteros. |
| [`@std.int64`] | Enteros de 64 bits, que un número de Lua no puede contener con exactitud. |
| [`@std.pattern`] | Globs de nombres de archivo como `*.lua` y `**`. |
| [`@std.regex`] | Expresiones regulares con PCRE2 y su JIT. |
| [`@std.peg`] | Analizadores construidos con reglas, con LPeg. |
| [`@std.shlex`] | Divide y une líneas de comandos como las lee un shell. |
| [`@std.template`] | Plantillas de texto y HTML, con salida escapada. |
| [`@std.url`] | URL como las analiza el estándar WHATWG, con cadenas de consulta. |
| [`@std.mime`] | El tipo MIME de un nombre de archivo, y las extensiones de un tipo. |
| [`@std.semver`] | Versiones semánticas: analiza, compara y busca coincidencias con rangos. |

## Ver también

- [Analiza texto](../guides/parsing.md): cómo elegir entre las herramientas de coincidencia.
- [Genera texto y HTML](../guides/templates.md): plantillas en la práctica.

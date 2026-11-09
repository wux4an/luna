---
title: luna y otras herramientas
order: 30
---

# luna y otras herramientas

Esta página compara luna con las herramientas que la gente considera con más frecuencia para el mismo trabajo. Cada sección dice qué hace bien la otra herramienta, cuándo luna es la mejor opción y cuándo no lo es.

## Lua estándar y LuaRocks

Lua 5.1 estándar es un intérprete pequeño. LuaRocks instala bibliotecas que otros han publicado. Luna ejecuta Lua 5.1.5, así que el código escrito para Lua estándar se ejecuta en `luna run`. Luna añade los módulos estándar de `@std` para archivos, redes, bases de datos, texto y más. También compila binarios, e incluye un linter, un formateador y una herramienta de documentación.

Elige luna cuando quieras un solo ejecutable que haga todo esto, y como resultado un binario. Elige Lua estándar con LuaRocks cuando necesites una biblioteca que solo existe en LuaRocks. Luna todavía no tiene gestor de paquetes: `luna add` no está implementado.

## LuaJIT

LuaJIT implementa Lua 5.1 con un compilador just-in-time y una interfaz de funciones externas (FFI) para llamar a bibliotecas de C. Luna no tiene JIT. Ejecuta el intérprete estándar de Lua 5.1, y no tiene FFI.

Elige LuaJIT cuando un programa pasa su tiempo en bucles numéricos intensivos, o cuando llama a bibliotecas de C mediante la FFI. Elige luna cuando quieras un solo binario estático con la biblioteca estándar, un compilador y las demás herramientas de este sitio.

## Deno y Bun

Deno y Bun ejecutan JavaScript y TypeScript. Cada uno tiene una biblioteca estándar amplia y un ecosistema de paquetes, y cada uno puede crear un solo ejecutable a partir de un programa.

Elige Deno o Bun cuando tu equipo escriba JavaScript o TypeScript, o cuando necesites paquetes de npm. Elige luna cuando tu código sea Lua, o cuando quieras un binario estático que no necesite un compilador en el host.

## Go

Go compila a binarios estáticos. Tiene tipos estáticos, una biblioteca estándar amplia y concurrencia integrada en el lenguaje.

Elige Go cuando un programa necesite tipos estáticos, o cuando quieras un ecosistema maduro y un equipo que ya conozca Go. Elige luna cuando el código sea Lua, cuando los usuarios u operadores deban cambiar los scripts sin recompilar, o cuando tu equipo conozca Lua.

## Cuándo no usar luna

Usa otra herramienta cuando se cumpla una de estas condiciones:

- Necesitas un binario para Windows, macOS o WebAssembly. Luna todavía no los compila.
- Necesitas una versión estable. Luna está en pre-alpha, y sus comandos y salidas pueden cambiar.
- Necesitas una biblioteca que existe solo en LuaRocks o solo con LuaJIT.

## Consulta también

- [Preguntas](faq.md): respuestas breves sobre qué es luna y qué no es.
- [Targets y modos de optimización](../reference/targets.md): los targets que luna compila hoy.

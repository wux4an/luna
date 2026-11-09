---
title: Tablas e iteración
order: 40
---

# Tablas e iteración

Estos módulos trabajan con los valores que guarda un programa: tablas, secuencias, iteradores, números e identificadores.

| Módulo | Para qué sirve |
|---|---|
| [`@std.tablex`] | Funciones auxiliares para tablas: copiar, combinar, filtrar, buscar, contar y comparar. |
| [`@std.iter`] | Iteradores sobre rangos, cadenas, tablas y listas, y sus cadenas de iteradores. |
| [`@std.collections`] | Mapas ordenados, conjuntos, colas, montículos, contadores y una caché LRU. |
| [`@std.class`] | Clases con herencia, y comprobaciones de la clase de un objeto. |
| [`@std.math`] | Matemáticas más allá de la biblioteca math de Lua: acotar, interpolar y funciones de enteros. |
| [`@std.random`] | Números aleatorios: un generador con semilla para pruebas, y uno seguro para secretos. |
| [`@std.uuid`] | UUID, ULID e identificadores ordenados por tiempo. |

Usa [`tablex.copy`] para copiar primero una tabla, de modo que una función cambie su propia copia y no la tabla de quien la llama.

## Ver también

- [Organiza y filtra las pruebas](../guides/tests.md): tablas de casos en las pruebas.
- [Aplica hash a contraseñas y cifra datos](../guides/secrets.md): valores aleatorios que un atacante no puede adivinar.

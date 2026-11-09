---
title: luna se compila a sí mismo
order: 10
---

# luna se compila a sí mismo

Luna está escrito en Lua y C, y contiene un compilador de C y C++. Así que luna puede compilarse a sí mismo. Esta página explica cómo funciona la cadena, y por qué luna la comprueba en cada arranque.

## Tres generaciones

El primer luna necesita un compilador, y luna no puede compilarse a sí mismo antes de que exista. Así que la cadena empieza desde fuera, y cada generación construye la siguiente.

1. **La generación 0** se construye en un contenedor Docker con Alpine Linux. El contenedor construye el enlazador LLD y las partes del backend que luna enlaza. Después construye un `luna` solo con el compilador, sin Lua. Este es el único paso que usa un compilador que luna no construyó por sí mismo.
2. **La generación 1** la construye xmake. Compila todo luna, el código de Lua y los módulos de `@std`, con la generación 0. El resultado es `./luna`, el ejecutable que usas.
3. **Las generaciones 2 y 3** las construye luna. `./luna` construye la generación 2 a partir de las mismas fuentes, y la generación 2 construye la generación 3.

## La comprobación de arranque

`xmake bootstrap` ejecuta los pasos dos y tres sin Docker y sin ninguna herramienta de tu sistema. Construye la generación 2 a partir de `./luna`, y después la generación 3 a partir de la generación 2. Compara los dos archivos con sus hashes SHA-256:

- Si difieren, la compilación falla con `self-hosting NOT reproducible: gen 2 != gen 3`.
- Si coinciden, imprime `fixed point: gen 2 == gen 3 byte for byte`. Luego ejecuta las pruebas rápidas con la generación 3, así que las pruebas verifican el compilador que produjo la cadena.

El nombre *punto fijo* viene de las matemáticas. Un compilador está en un punto fijo cuando compilarse a sí mismo da de nuevo el mismo compilador.

## Por qué importa la comprobación

Si el compilador tuviera un error que cambiara su propia salida, la generación 2 y la generación 3 serían distintas, y la comprobación lo detectaría. Cuando coinciden, la cadena demuestra dos cosas. Luna puede compilarse a sí mismo sin nada externo, y su salida depende solo de sus fuentes y banderas.

## La alternativa

Luna podría distribuir un compilador precompilado y construir a partir de él. Sería más rápido, pero el primer compilador sería un archivo que nadie puede verificar. En cambio, luna construye la generación 0 a partir de fuentes fijadas, así que cada versión de la cadena es una que puedes reconstruir.

Consulta también: [Un compilador de C dentro](compiler.md) para saber qué contiene el compilador, y [Un solo binario](../concepts/binary.md) para entender por qué el binario es grande.

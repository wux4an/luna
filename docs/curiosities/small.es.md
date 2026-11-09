---
title: Por qué el hola mundo es pequeño
order: 20
---

# Por qué el hola mundo es pequeño

Un programa que imprime una línea se convierte en un binario de unos 266 KB. Ese archivo se ejecuta en cualquier máquina Linux x86_64, sin tener nada más instalado. Esta página muestra adónde van los bytes. [Ejecutar y compilar](../concepts/runtime.md) explica el diseño que hay detrás.

## Los tamaños

El proyecto de [Tu primer proyecto](../start/project.md) se compila a estos tamaños:

| Modo | Bytes |
|---|---|
| `-O speed` (el valor por defecto) | 272,152 |
| `-O size` | 235,192 |
| `-O debug` | 1,174,992 |

`-O size` ahorra 36,960 bytes. `-O debug` conserva el código que los otros dos modos eliminan, además de la información de depuración.

## Adónde van los bytes

`luna readelf -S` lista las secciones de un binario. Filtra las dos más grandes:

```sh
luna readelf -S dist/hello | grep -E "\.rodata|\.text"
```

```text
  [ 2] .rodata           PROGBITS        0000000000200260 000260 00867c 00 AMS  0   0 32
  [ 5] .text             PROGBITS        000000000020fdc0 00edc0 03239b 00  AX  0   0 64
```

La columna `Size` da el tamaño en hexadecimal. `03239b` son 205,723 bytes de código, y `00867c` son 34,428 bytes de datos de solo lectura.

El código es la máquina virtual de Lua, y las funciones de C que llama: el formato de cadenas, la asignación de memoria y las partes de la biblioteca C que usa Lua. Tu programa añade solo su bytecode, que es pequeño. La mayor parte del binario es igual para cualquier programa de Lua.

## Por qué no hay nada más

Cuatro decisiones mantienen el binario pequeño:

- **Enlace estático.** El binario contiene su biblioteca C. No necesita cargador dinámico ni bibliotecas compartidas, así que el archivo ELF no tiene entrada de intérprete. Puedes comprobarlo con `luna readelf -l dist/hello`, que no lista ninguna cabecera `INTERP`.
- **Bytecode.** El programa se compila antes de la compilación, y el binario contiene solo el bytecode, no un analizador.
- **Solo los módulos estándar que el programa requiere.** Un programa sin un `require` de un módulo estándar no obtiene ninguno.
- **Optimización de tamaño a petición.** `-O size` hace el código más pequeño, a costa de algo de velocidad.

## Dónde crece el tamaño

Cada módulo estándar que usa un programa añade su código. El [acortador de enlaces](../projects/shortener.md) usa HTTP, una base de datos y un generador aleatorio, y su binario ocupa 4.4 MB. La diferencia viene de los módulos, no del programa.

Consulta también: [Un solo binario](../concepts/binary.md) para saber qué contiene el propio ejecutable `luna`.

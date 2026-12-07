---
title: Targets y modos de optimización
order: 40
---

# Targets y modos de optimización

Un target es el sistema operativo y la CPU en los que se ejecuta un binario. `luna build` compila para el equipo anfitrión por defecto. La opción `-t`, o `targets` en `[build]`, pide otros. La opción `-O` elige para qué se optimiza el binario.

## Targets soportados

Luna compila ejecutables estáticos para Linux con la biblioteca C musl. Hoy funcionan tres CPU:

| Escribes | Triple | CPU |
|---|---|---|
| `linux/amd64`, `amd64`, `x86_64`, `x86_64-linux-musl` | `x86_64-unknown-linux-musl` | x86 de 64 bits |
| `linux/arm64`, `arm64`, `aarch64`, `aarch64-linux-musl` | `aarch64-unknown-linux-musl` | Arm de 64 bits |
| `linux/rv64`, `rv64`, `riscv64`, `riscv64-linux-musl` | `riscv64-unknown-linux-musl` | RISC-V de 64 bits |
| `windows/amd64`, `x86_64-windows-gnu` | `x86_64-unknown-windows-gnu` | Windows, x86 de 64 bits (mingw-w64, UCRT) |
| `macos/arm64`, `aarch64-macos` | `aarch64-apple-darwin` | macOS, Arm de 64 bits |
| `macos/amd64`, `x86_64-macos` | `x86_64-apple-darwin` | macOS, x86 de 64 bits |

Cada forma nombra el mismo target. La primera forma, `os/arch`, es la que conviene usar. Un nombre de CPU solo, como `arm64`, significa Linux. Los triples `aarch64-linux-musl` y `x86_64-unknown-linux-musl` también se aceptan; cualquier entorno distinto de `musl` se rechaza.

Los programas de Windows y macOS se compilan desde Linux. Aún no todos los módulos de `@std` funcionan allí: un programa que requiere uno que no funciona se rechaza con `E0413`, y `internals/specs/release-pipeline.md` los lista. El binario de Windows es estático sobre la UCRT; el de macOS solo es dinámico sobre libSystem.

## Targets que luna rechaza

Luna rechaza un target que aún no compila con un código de error. Los códigos se describen en [Códigos de error y de lint](codes.md).

| Escribes | Resultado |
|---|---|
| `wasm`, `wasi`, `freebsd`, `windows/arm64` | `E0403`: el sistema operativo aún no está soportado. |
| `linux/arm`, `linux/x86` | `E0403`: el formato del bytecode de Lua es distinto del anfitrión (32 bits). |

Luna escribe bytecode de Lua 5.1, y su tamaño y orden de bytes deben coincidir con los del target. Los tres targets de arriba comparten el formato de 64 bits little-endian del anfitrión, así que el mismo bytecode se ejecuta en todos ellos.

## Modos de optimización

La opción `-O`, o `optimize` en `[build]`, toma uno de tres valores. Por defecto es `speed`.

| Modo | Opciones del compilador de C | Binario |
|---|---|---|
| `speed` | `-O2`, `-ffunction-sections -fdata-sections` | El más rápido. Se elimina el código no usado y se quitan los símbolos. |
| `size` | `-Os`, `-ffunction-sections -fdata-sections` | El más pequeño. Se elimina el código no usado y se quitan los símbolos. |
| `debug` | `-O0 -g` | Conserva todo, incluida la información de depuración. No se elimina nada. |

Ningún modo elimina la información de línea del código Lua, así que un traceback sigue mostrando el archivo y la línea.

## Tamaños de un hola mundo

Medido con esta versión de luna en `linux/amd64`, un programa que llama a `print` ocupa unos 265 KiB con `-O speed`, unos 230 KiB con `-O size` y unos 1.1 MiB con `-O debug`. Los tamaños cambian con la versión de luna. Consulta [Haz un binario más pequeño](../guides/size.md).

## Ver también

- [Compila para otra CPU](../guides/cross.md): compilar para `linux/arm64` desde otra máquina.
- [Luna.toml](toml.md): la tabla `[build]`.

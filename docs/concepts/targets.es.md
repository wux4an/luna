---
title: Targets
order: 80
---

# Targets

Un target es el sistema operativo y la CPU en los que se ejecuta un binario. Lo indicas con `-t`, en la forma `os/arch`: `linux/amd64`, `linux/arm64` o `linux/rv64`. Luna traduce cada nombre al triple que usa su compilador. `amd64` significa `x86_64`, `arm64` significa `aarch64` y `rv64` significa `riscv64`. Un nombre sin sistema operativo, como `-t arm64`, significa Linux.

| Target | Triple | CPU |
|---|---|---|
| `linux/amd64` | `x86_64-linux-musl` | Intel y AMD de 64 bits |
| `linux/arm64` | `aarch64-linux-musl` | ARM de 64 bits |
| `linux/rv64` | `riscv64-linux-musl` | RISC-V de 64 bits |

Windows, macOS y WebAssembly están planificados. Nombrar uno ahora falla con un error. Para macOS, el error es `E0403: macos/arm64: operating system not supported yet`.

## Binarios de Linux estáticos

Cada target de Linux usa musl, una biblioteca C pequeña, y cada binario es estático. Un binario lleva su propia biblioteca C, así que no necesita `libc.so` ni un cargador dinámico en la máquina donde se ejecuta. La alternativa, enlazar con la biblioteca C del sistema, solo funciona en máquinas con una versión compatible. Luna eligió binarios estáticos para que un binario compilado una vez se ejecute en cualquier máquina Linux de su CPU.

## Un bundle por target

Un target necesita su bundle: la biblioteca C, sus cabeceras y las bibliotecas de runtime para esa CPU. El bundle de `x86_64` viene con la compilación por defecto. Para los demás, compila el bundle una vez. [Instala luna](../start/install.md) enumera los comandos.

Luna acepta solo targets de 64 bits con orden de bytes little-endian. El bytecode de Lua 5.1 depende del tamaño de sus números y del orden de bytes, así que los tres targets de Linux son los que coinciden.

## Binarios reproducibles

Luna da los mismos bytes para las mismas fuentes. Los nombres de archivo dentro de un binario son relativos a la raíz del proyecto, y no entra en él ninguna marca de tiempo ni ruta de compilación. Compila una copia de un proyecto en otra directorio y compara los dos binarios:

```sh
cp -r hello ../hello-copy
(cd ../hello-copy && luna build)
cmp dist/hello ../hello-copy/dist/hello && echo "the same bytes"
```

```text
the same bytes
```

Los binarios reproducibles te permiten comprobar lo que distribuyes. Compila el proyecto tú mismo y compara los bytes con el archivo que recibiste.

## Varios targets a la vez

Pasa `-t` más de una vez para compilar para varios targets en un solo comando. Cada binario toma su nombre del target:

```sh
luna build -t linux/amd64 -t linux/arm64
```

```text
☾ luna build  hello 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built hello 0.1.0 in 0.7 s
  dist/hello-linux-amd64   266 KB
  dist/hello-linux-arm64   270 KB
```

Con `-o`, solo puedes nombrar un target, porque un archivo no puede contener varios programas. El comando entonces se detiene con un error. [Tu primer proyecto](../start/project.md) compila un target a la vez.

## Los tamaños cambian según la CPU

El mismo proyecto pequeño se compila a tamaños distintos para cada target. Medido aquí con el modo por defecto `-O speed`, el proyecto de [Tu primer proyecto](../start/project.md) da 266 KB para `linux/amd64`, 270 KB para `linux/arm64` y 221 KB para `linux/rv64`. Los modos `-O` cambian el tamaño en todos los targets, como muestra [Ejecutar y compilar](runtime.md).

Consulta también: [Instala luna](../start/install.md) para los bundles de target, y la [referencia de targets](../reference/targets.md) para la tabla de modos `-O`.

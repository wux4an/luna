---
title: Compilar para otra CPU
order: 80
---

# Compilar para otra CPU

`luna build` compila un binario para la máquina en la que corre, salvo que pidas otro target. Pasa `-t` con el target para compilar para otra CPU. Esta guía compila un programa para Linux de 64 bits en Arm desde una máquina x86, y comprueba el resultado.

## Compilar para otro target

Pasa a `-t` el target, y a `-o` el nombre del binario:

```sh
luna build hello.lua -t linux/arm64 -o hello-arm64
```

Los targets son `linux/amd64`, `linux/arm64`, `linux/rv64`, `windows/amd64`, `macos/arm64` y `macos/amd64`. Cada uno tiene también una forma corta, como `arm64` o `rv64`. Ver [Targets y modos de optimización](../reference/targets.md) para cada forma de escribirlos.

## Revisar la CPU del binario

`luna readelf` muestra la cabecera de un archivo ELF, el formato de los binarios de Linux. Su línea `Machine` indica la CPU:

```sh
luna readelf -h hello-arm64
```

```text
ELF Header:
  Magic:   7f 45 4c 46 02 01 01 00 00 00 00 00 00 00 00 00
  Class:                             ELF64
  Data:                              2's complement, little endian
  Version:                           1 (current)
  OS/ABI:                            UNIX - System V
  ABI Version:                       0
  Type:                              EXEC (Executable file)
  Machine:                           AArch64
  Version:                           0x1
  Entry point address:               0x21dcc0
  Start of program headers:          64 (bytes into file)
  Start of section headers:          275152 (bytes into file)
```

La línea `Machine` dice `AArch64`, el nombre de Arm de 64 bits. Ejecuta el binario en una máquina Linux de Arm de 64 bits. En una máquina x86, `qemu-aarch64` también ejecuta el binario.

## Compilar para varios targets

Varios `-t` compilan varios binarios. Sin `-o`, cada binario recibe el nombre del programa, el sistema operativo y la CPU. En un proyecto, los binarios van al directorio `output` de `[build]`. Ver [Configurar un proyecto](config.md).

```sh
luna build hello.lua -t linux/amd64 -t linux/arm64
```

## Qué puede salir mal

- `error[E0403]` significa que el target todavía no está soportado. WebAssembly, FreeBSD y las CPU de 32 bits aún no se compilan. Ver [Solución de problemas](../help/troubleshooting.md).
- `error[E0408]` significa que se dio `-o` con varios targets. Quita `-o`, o compila cada target por separado.

## Ver también

- [Compilar C con luna cc](native.md): el compilador de C compila para los mismos targets.
- [Hacer un binario más pequeño](size.md): los modos de optimización.

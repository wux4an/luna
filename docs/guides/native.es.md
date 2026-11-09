---
title: Compilar C con luna cc
order: 110
---

# Compilar C con luna cc

`luna cc` es un compilador de C completo, incluido en `luna`. No necesita ningún compilador en la máquina, y compila para los mismos destinos que `luna build`. `luna c++` compila C++ de la misma forma. Esta guía compila un programa pequeño en C y lo ejecuta.

## Compilar un programa

Escribe el programa en C en un archivo, y pásalo a `luna cc` con `-o`:

```c
#include <stdio.h>

int main(void) {
  printf("Hello from C\n");
  return 0;
}
```

```sh
luna cc hello.c -o hello
./hello
```

El compilador no imprime nada cuando termina bien. El programa imprime:

```text
Hello from C
```

## Compilar para otra CPU

Pasa `--target` con una tupla para compilar para otra CPU. La tupla es `aarch64-unknown-linux-musl` para Arm de 64 bits, y `x86_64-unknown-linux-musl` para x86 de 64 bits. La herramienta `readelf` de luna comprueba el resultado:

```sh
luna cc --target=aarch64-unknown-linux-musl hello.c -o hello-arm64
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
  Entry point address:               0x2111c0
  Start of program headers:          64 (bytes into file)
  Start of section headers:          171736 (bytes into file)
```

## Usar las herramientas del toolchain

Las herramientas que necesita un toolchain de C están incluidas en `luna`, con los mismos argumentos que sus equivalentes de LLVM y binutils. Son `ar`, `ranlib`, `objcopy`, `strip`, `nm` y `readelf`. Por ejemplo, `luna ar rcs libhello.a hello.o` crea una biblioteca estática. Ejecuta `luna --help` para verlas todas.

## Ejecutar el compilador desde un script

[`@std.cc`] ejecuta el mismo compilador desde un script. Funciona solo con `luna run`, no en un binario que hace `luna build`.

## Qué puede salir mal

- Un error de compilación muestra el mensaje del compilador, y el comando termina con `1`. Lee el primer error: los siguientes suelen venir de él.
- Un destino que luna todavía no compila se rechaza. Consulta [Destinos y modos de optimización](../reference/targets.md).

## Ver también

- [Compilar para otra CPU](cross.md): los mismos destinos para programas en Lua.
- [El comando luna](../reference/cli.md): las herramientas incluidas y sus opciones.

---
title: Compila C amb luna cc
order: 110
---

# Compila C amb luna cc

`luna cc` és un compilador de C complet, integrat dins de `luna`. No necessita cap compilador a la màquina, i compila per als mateixos objectius que `luna build`. `luna c++` compila C++ de la mateixa manera. Aquesta guia compila un petit programa en C i l'executa.

## Compila un programa

Escriu el programa en C en un fitxer, i passa'l a `luna cc` amb `-o`:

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

El compilador no imprimeix res quan té èxit. El programa imprimeix:

```text
Hello from C
```

## Compila per a una altra CPU

Passa `--target` amb un triple per compilar per a una altra CPU. El triple és `aarch64-unknown-linux-musl` per a Arm de 64 bits, i `x86_64-unknown-linux-musl` per a x86 de 64 bits. L'eina `readelf` de luna comprova el resultat:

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

## Fes servir les eines de la cadena de compilació

Les eines que necessita una cadena de compilació de C estan integrades a `luna` amb els mateixos arguments que les seves equivalents de LLVM i binutils. Són `ar`, `ranlib`, `objcopy`, `strip`, `nm` i `readelf`. Per exemple, `luna ar rcs libhello.a hello.o` crea una biblioteca estàtica. Executa `luna --help` per veure-les totes.

## Executa el compilador des d'un script

[`@std.cc`] executa el mateix compilador des d'un script. Funciona només amb `luna run`, no en un binari que fa `luna build`.

## Què pot sortir malament

- Un error de compilació imprimeix el missatge del compilador, i l'ordre surt amb `1`. Llegeix el primer error: els següents sovint en depenen.
- Un objectiu que luna encara no compila es rebutja. Vegeu [Objectius i modes d'optimització](../reference/targets.md).

## Vegeu també

- [Compila per a una altra CPU](cross.md): els mateixos objectius per als programes Lua.
- [L'ordre luna](../reference/cli.md): les eines integrades i els seus paràmetres.

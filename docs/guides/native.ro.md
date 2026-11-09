---
title: Compilează C cu luna cc
order: 110
---

# Compilează C cu luna cc

`luna cc` este un compilator C complet, inclus în `luna`. Nu are nevoie de un compilator pe mașină și compilează pentru aceleași ținte ca `luna build`. `luna c++` compilează C++ în același mod. Acest ghid compilează un program C mic și îl rulează.

## Compilează un program

Scrie programul C într-un fișier și transmite-l lui `luna cc` cu `-o`:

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

Compilatorul nu afișează nimic când reușește. Programul afișează:

```text
Hello from C
```

## Compilează pentru alt CPU

Dă `--target` cu un triplet ca să compilezi pentru alt CPU. Tripletul este `aarch64-unknown-linux-musl` pentru Arm pe 64 de biți și `x86_64-unknown-linux-musl` pentru x86 pe 64 de biți. Unealta `readelf` din luna verifică rezultatul:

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

## Folosește uneltele toolchain-ului

Uneltele de care are nevoie un toolchain C sunt incluse în `luna`, cu aceleași argumente ca echivalentele lor din LLVM și binutils. Ele sunt `ar`, `ranlib`, `objcopy`, `strip`, `nm` și `readelf`. De exemplu, `luna ar rcs libhello.a hello.o` creează o bibliotecă statică. Rulează `luna --help` ca să le vezi pe toate.

## Rulează compilatorul dintr-un script

[`@std.cc`] rulează același compilator dintr-un script. Funcționează doar sub `luna run`, nu într-un binar făcut de `luna build`.

## Ce poate merge greșit

- O eroare de compilare afișează mesajul compilatorului, iar comanda iese cu `1`. Citește prima eroare: cele următoare vin adesea din ea.
- O țintă pe care luna nu o construiește încă este refuzată. Vezi [Ținte și moduri de optimizare](../reference/targets.md).

## Vezi și

- [Construiește pentru alt CPU](cross.md): aceleași ținte pentru programe Lua.
- [Comanda luna](../reference/cli.md): uneltele integrate și opțiunile lor.

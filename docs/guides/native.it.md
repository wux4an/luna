---
title: Compilare C con luna cc
order: 110
---

# Compilare C con luna cc

`luna cc` è un compilatore C completo, incluso in `luna`. Non richiede un compilatore installato sulla macchina, e compila per gli stessi target di `luna build`. `luna c++` compila C++ allo stesso modo. Questa guida compila un piccolo programma C e lo esegue.

## Compilare un programma

Scrivi il programma C in un file, e passalo a `luna cc` con `-o`:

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

Il compilatore non stampa nulla quando riesce. Il programma stampa:

```text
Hello from C
```

## Compilare per un'altra CPU

Passa `--target` con una tripla per compilare per un'altra CPU. La tripla è `aarch64-unknown-linux-musl` per l'Arm a 64 bit, e `x86_64-unknown-linux-musl` per il x86 a 64 bit. Lo strumento `readelf` di luna controlla il risultato:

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

## Usare gli strumenti della toolchain

Gli strumenti che una toolchain C richiede sono inclusi in `luna`, con gli stessi argomenti dei loro equivalenti di LLVM e binutils. Sono `ar`, `ranlib`, `objcopy`, `strip`, `nm` e `readelf`. Per esempio, `luna ar rcs libhello.a hello.o` crea una libreria statica. Esegui `luna --help` per vederli tutti.

## Eseguire il compilatore da uno script

[`@std.cc`] esegue lo stesso compilatore da uno script. Funziona solo con `luna run`, non in un binario creato da `luna build`.

## Cosa può andare storto

- Un errore di compilazione stampa il messaggio del compilatore, e il comando termina con `1`. Leggi il primo errore: quelli successivi spesso ne derivano.
- Un target che luna non compila ancora viene rifiutato. Vedi [Target e modalità di ottimizzazione](../reference/targets.md).

## Vedi anche

- [Compilare per un'altra CPU](cross.md): gli stessi target per i programmi Lua.
- [Il comando luna](../reference/cli.md): gli strumenti inclusi e i loro flag.

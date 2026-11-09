---
title: Compiler du C avec luna cc
order: 110
---

# Compiler du C avec luna cc

`luna cc` est un compilateur C complet, intégré à `luna`. Il n'a besoin d'aucun compilateur installé sur la machine, et il compile pour les mêmes cibles que `luna build`. `luna c++` compile du C++ de la même façon. Ce guide compile un petit programme C et l'exécute.

## Compiler un programme

Écrivez le programme C dans un fichier, et passez-le à `luna cc` avec `-o` :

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

Le compilateur n'affiche rien quand tout réussit. Le programme affiche :

```text
Hello from C
```

## Compiler pour un autre processeur

Passez `--target` avec un triplet pour compiler pour un autre processeur. Le triplet est `aarch64-unknown-linux-musl` pour l'Arm 64 bits, et `x86_64-unknown-linux-musl` pour le x86 64 bits. L'outil `readelf` de luna vérifie le résultat :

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

## Utiliser les outils de la chaîne de compilation

Les outils dont une chaîne de compilation C a besoin sont intégrés à `luna`, avec les mêmes arguments que leurs équivalents de LLVM et de binutils. Ce sont `ar`, `ranlib`, `objcopy`, `strip`, `nm` et `readelf`. Par exemple, `luna ar rcs libhello.a hello.o` crée une bibliothèque statique. Lancez `luna --help` pour les voir tous.

## Lancer le compilateur depuis un script

[`@std.cc`] lance le même compilateur depuis un script. Cela ne fonctionne que sous `luna run`, pas dans un binaire produit par `luna build`.

## Ce qui peut mal tourner

- Une erreur de compilation affiche le message du compilateur, et la commande se termine avec `1`. Lisez la première erreur : les suivantes en découlent souvent.
- Une cible que luna ne compile pas encore est refusée. Voir [Cibles et modes d'optimisation](../reference/targets.md).

## Voir aussi

- [Compiler pour un autre processeur](cross.md) : les mêmes cibles, pour les programmes Lua.
- [La commande luna](../reference/cli.md) : les outils intégrés et leurs options.

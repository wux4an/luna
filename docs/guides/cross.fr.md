---
title: Compiler pour un autre processeur
order: 80
---

# Compiler pour un autre processeur

`luna build` compile un binaire pour la machine où il tourne, sauf si vous demandez une autre cible. Passez `-t` avec la cible pour compiler pour un autre processeur. Ce guide compile un programme pour Linux sur Arm 64 bits depuis une machine x86, puis vérifie le résultat.

## Compiler pour une autre cible

Donnez à `-t` la cible, et à `-o` le nom du binaire :

```sh
luna build hello.lua -t linux/arm64 -o hello-arm64
```

Les cibles sont `linux/amd64`, `linux/arm64`, `linux/rv64`, `windows/amd64`, `macos/arm64` et `macos/amd64`. Chacune a aussi une forme courte, comme `arm64` ou `rv64`. Voir [Cibles et modes d'optimisation](../reference/targets.md) pour chaque écriture.

## Vérifier le processeur du binaire

`luna readelf` affiche l'en-tête d'un fichier ELF, le format des binaires Linux. Sa ligne `Machine` nomme le processeur :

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

La ligne `Machine` indique `AArch64`, le nom de l'Arm 64 bits. Exécutez le binaire sur une machine Linux Arm 64 bits. Sur une machine x86, `qemu-aarch64` exécute aussi le binaire.

## Compiler pour plusieurs cibles

Plusieurs options `-t` compilent plusieurs binaires. Sans `-o`, chaque binaire prend le nom du programme, du système d'exploitation et du processeur. Dans un projet, les binaires vont dans le dossier `output` de `[build]`. Voir [Configurer un projet](config.md).

```sh
luna build hello.lua -t linux/amd64 -t linux/arm64
```

## Ce qui peut mal tourner

- `error[E0403]` signifie que la cible n'est pas encore prise en charge. WebAssembly, FreeBSD et les processeurs 32 bits ne sont pas encore pris en charge. Voir [Dépannage](../help/troubleshooting.md).
- `error[E0408]` signifie que `-o` a été donné avec plusieurs cibles. Retirez `-o`, ou compilez chaque cible séparément.

## Voir aussi

- [Compiler du C avec luna cc](native.md) : le compilateur C compile pour les mêmes cibles.
- [Rendre un binaire plus petit](size.md) : les modes d'optimisation.

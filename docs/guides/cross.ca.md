---
title: Compila per a una altra CPU
order: 80
---

# Compila per a una altra CPU

`luna build` compila un binari per a la màquina on s'executa, tret que demanis un altre objectiu. Passa `-t` amb l'objectiu per compilar per a una CPU diferent. Aquesta guia compila un programa per a Linux de 64 bits en ARM en una màquina x86, i en comprova el resultat.

## Compila per a un altre objectiu

Dona a `-t` l'objectiu, i a `-o` el nom del binari:

```sh
luna build hello.lua -t linux/arm64 -o hello-arm64
```

Els objectius són `linux/amd64`, `linux/arm64`, `linux/rv64`, `windows/amd64`, `macos/arm64` i `macos/amd64`. Cada un també té una forma curta, com `arm64` o `rv64`. Vegeu [Objectius i modes d'optimització](../reference/targets.md) per a totes les formes d'escriure'ls.

## Comprova la CPU del binari

`luna readelf` mostra la capçalera d'un fitxer ELF, el format dels binaris de Linux. La seva línia `Machine` indica la CPU:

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

La línia `Machine` diu `AArch64`, el nom de l'ARM de 64 bits. Executa el binari en una màquina Linux ARM de 64 bits. En una màquina x86, `qemu-aarch64` també executa el binari.

## Compila per a diversos objectius

Diversos `-t` compilen diversos binaris. Sense `-o`, cada binari rep el nom del programa, el sistema operatiu i la CPU. En un projecte, els binaris van al directori `output` de `[build]`. Vegeu [Configura un projecte](config.md).

```sh
luna build hello.lua -t linux/amd64 -t linux/arm64
```

## Què pot sortir malament

- `error[E0403]` vol dir que l'objectiu encara no està suportat. WebAssembly, FreeBSD i les CPU de 32 bits encara no es compilen. Vegeu [Resolució de problemes](../help/troubleshooting.md).
- `error[E0408]` vol dir que s'ha donat `-o` amb diversos objectius. Treu `-o`, o compila cada objectiu per separat.

## Vegeu també

- [Compila C amb luna cc](native.md): el compilador de C compila per als mateixos objectius.
- [Fes un binari més petit](size.md): els modes d'optimització.

---
title: Compile para outra CPU
order: 80
---

# Compile para outra CPU

`luna build` gera um binário para a máquina em que roda, a menos que você peça outro alvo. Passe `-t` com o alvo para compilar para outra CPU. Este guia compila um programa para Linux em Arm de 64 bits, em uma máquina x86, e verifica o resultado.

## Compile para outro alvo

Passe em `-t` o alvo, e em `-o` o nome do binário:

```sh
luna build hello.lua -t linux/arm64 -o hello-arm64
```

Os alvos são `linux/amd64`, `linux/arm64`, `linux/rv64`, `windows/amd64`, `macos/arm64` e `macos/amd64`. Cada um também tem uma forma curta, como `arm64` ou `rv64`. Veja [Alvos e modos de otimização](../reference/targets.md) para todas as grafias.

## Verifique a CPU do binário

`luna readelf` mostra o cabeçalho de um arquivo ELF, o formato dos binários Linux. Sua linha `Machine` indica a CPU:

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

A linha `Machine` diz `AArch64`, o nome do Arm de 64 bits. Execute o binário em uma máquina Linux Arm de 64 bits. Em uma máquina x86, `qemu-aarch64` também executa o binário.

## Compile para vários alvos

Vários `-t` geram vários binários. Sem `-o`, cada binário recebe o nome do programa, do sistema operacional e da CPU. Em um projeto, os binários vão para o diretório `output` de `[build]`. Veja [Configure um projeto](config.md).

```sh
luna build hello.lua -t linux/amd64 -t linux/arm64
```

## O que pode dar errado

- `error[E0403]` significa que o alvo ainda não é suportado. WebAssembly, FreeBSD e as CPUs de 32 bits ainda não são compilados. Veja [Solução de problemas](../help/troubleshooting.md).
- `error[E0408]` significa que `-o` foi passado com vários alvos. Remova `-o`, ou compile cada alvo separadamente.

## Veja também

- [Compile C com luna cc](native.md): o compilador C gera binários para os mesmos alvos.
- [Deixe um binário menor](size.md): os modos de otimização.

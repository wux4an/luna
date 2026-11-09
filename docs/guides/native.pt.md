---
title: Compilar C com o luna cc
order: 110
---

# Compilar C com o luna cc

`luna cc` é um compilador C completo, embutido no `luna`. Ele não precisa de compilador instalado na máquina, e compila para os mesmos alvos que `luna build`. `luna c++` compila C++ do mesmo jeito. Este guia compila um pequeno programa em C e o executa.

## Compilar um programa

Escreva o programa em C em um arquivo e passe-o para `luna cc` com `-o`:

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

O compilador não imprime nada quando funciona. O programa imprime:

```text
Hello from C
```

## Compilar para outra CPU

Passe `--target` com um triplo para compilar para outra CPU. O triplo é `aarch64-unknown-linux-musl` para Arm de 64 bits, e `x86_64-unknown-linux-musl` para x86 de 64 bits. A ferramenta `readelf` do luna verifica o resultado:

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

## Usar as ferramentas do toolchain

As ferramentas que um toolchain de C precisa vêm embutidas no `luna`, com os mesmos argumentos das suas equivalentes do LLVM e do binutils. São elas `ar`, `ranlib`, `objcopy`, `strip`, `nm` e `readelf`. Por exemplo, `luna ar rcs libhello.a hello.o` cria uma biblioteca estática. Rode `luna --help` para ver todas.

## Rodar o compilador a partir de um script

[`@std.cc`] roda o mesmo compilador a partir de um script. Funciona apenas com `luna run`, não em um binário que `luna build` gera.

## O que pode dar errado

- Um erro de compilação imprime a mensagem do compilador, e o comando termina com `1`. Leia o primeiro erro: os seguintes costumam decorrer dele.
- Um alvo que o luna ainda não compila é recusado. Veja [Alvos e modos de otimização](../reference/targets.md).

## Veja também

- [Compilar para outra CPU](cross.md): os mesmos alvos, para programas Lua.
- [O comando luna](../reference/cli.md): as ferramentas embutidas e as opções delas.

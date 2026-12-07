---
title: Alvos e modos de otimização
order: 40
---

# Alvos e modos de otimização

Um alvo é o sistema operacional e a CPU em que um binário roda. O `luna build` gera para o host por padrão. A flag `-t`, ou `targets` em `[build]`, pede outros. A flag `-O` escolhe para o que o binário é otimizado.

## Alvos suportados

O luna gera executáveis estáticos para Linux com a biblioteca C musl. Três CPUs funcionam hoje:

| Você escreve | Tripla | CPU |
|---|---|---|
| `linux/amd64`, `amd64`, `x86_64`, `x86_64-linux-musl` | `x86_64-unknown-linux-musl` | x86 de 64 bits |
| `linux/arm64`, `arm64`, `aarch64`, `aarch64-linux-musl` | `aarch64-unknown-linux-musl` | Arm de 64 bits |
| `linux/rv64`, `rv64`, `riscv64`, `riscv64-linux-musl` | `riscv64-unknown-linux-musl` | RISC-V de 64 bits |
| `windows/amd64`, `x86_64-windows-gnu` | `x86_64-unknown-windows-gnu` | Windows, x86 de 64 bits (mingw-w64, UCRT) |
| `macos/arm64`, `aarch64-macos` | `aarch64-apple-darwin` | macOS, Arm de 64 bits |
| `macos/amd64`, `x86_64-macos` | `x86_64-apple-darwin` | macOS, x86 de 64 bits |

Cada forma nomeia o mesmo alvo. A primeira forma, `os/arch`, é a que você deve usar. Um nome de CPU sem sistema, como `arm64`, significa Linux. As triplas `aarch64-linux-musl` e `x86_64-unknown-linux-musl` também são aceitas; qualquer outro ambiente que não seja `musl` é recusado.

Os programas de Windows e macOS são compilados a partir do Linux. Nem todos os módulos de `@std` funcionam lá ainda: um programa que requer um que não funciona é recusado com `E0413`, e `internals/specs/release-pipeline.md` os lista. O binário do Windows é estático sobre a UCRT; o do macOS é dinâmico apenas sobre libSystem.

## Alvos que o luna recusa

O luna recusa um alvo que ainda não gera com um código de erro. Os códigos são descritos em [Códigos de erro e de lint](codes.md).

| Você escreve | Resultado |
|---|---|
| `wasm`, `wasi`, `freebsd`, `windows/arm64` | `E0403`: o sistema operacional ainda não é suportado. |
| `linux/arm`, `linux/x86` | `E0403`: o formato de bytecode do Lua difere do host (32 bits). |

O luna escreve bytecode do Lua 5.1, e o seu tamanho e a sua ordem de bytes devem coincidir com os do alvo. Os três alvos acima compartilham o formato de 64 bits little-endian do host, então o mesmo bytecode roda nos três.

## Modos de otimização

A flag `-O`, ou `optimize` em `[build]`, aceita um de três valores. O padrão é `speed`.

| Modo | Flags do compilador C | Binário |
|---|---|---|
| `speed` | `-O2`, `-ffunction-sections -fdata-sections` | O mais rápido. O código não usado é removido e os símbolos são retirados. |
| `size` | `-Os`, `-ffunction-sections -fdata-sections` | O menor. O código não usado é removido e os símbolos são retirados. |
| `debug` | `-O0 -g` | Mantém tudo, incluindo as informações de depuração. Nada é removido. |

Nenhum modo remove as informações de linha do código Lua, então um traceback ainda mostra o arquivo e a linha.

## Tamanhos de um hello world

Medido com esta versão do luna em `linux/amd64`, um programa que chama `print` tem cerca de 265 KiB com `-O speed`, cerca de 230 KiB com `-O size` e cerca de 1.1 MiB com `-O debug`. Os tamanhos mudam com a versão do luna. Veja [Deixe um binário menor](../guides/size.md).

## Veja também

- [Gere para outra CPU](../guides/cross.md): gerar para `linux/arm64` em outra máquina.
- [Luna.toml](toml.md): a tabela `[build]`.

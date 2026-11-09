---
title: Perguntas
order: 10
---

# Perguntas

## O que é o luna?

O luna é um runtime e toolchain de Lua 5.1 em um único executável estático. `luna run` executa um script Lua. `luna build` transforma um programa em um binário estático que roda sozinho, sem nada mais instalado.

## Preciso instalar o Lua antes?

Não. O executável `luna` contém o Lua 5.1.5, as suas bibliotecas padrão e os módulos de @std. O `luna build` coloca o mesmo runtime em cada binário que gera.

## Preciso de um compilador de C?

Não. O luna contém Clang, LLVM e LLD. Ele nunca executa uma ferramenta do seu sistema. `luna cc` e `luna c++` são compiladores completos embutidos no `luna`.

## Posso baixar uma versão publicada?

Ainda não. O luna não tem versões pré-compiladas. Construa-o a partir do código-fonte com o xmake e o Docker, como descreve o README do repositório.

## Para quais sistemas o luna pode gerar binários?

O luna gera binários Linux que usam a biblioteca C musl, para `linux/amd64`, `linux/arm64` e `linux/rv64`. Windows, macOS e WebAssembly estão planejados, e ainda não estão disponíveis. Veja [Alvos e modos de otimização](../reference/targets.md).

## Qual é o tamanho de um binário?

Um programa que chama `print` tem 271,672 bytes com o `-O speed` padrão, cerca de 265 KiB. Esta versão do luna mediu isso em `linux/amd64`. Com `-O size`, fica em torno de 230 KiB. Veja [Deixar um binário menor](../guides/size.md).

## O luna é estável?

Não. O luna está em pré-alpha. Comandos, opções e saídas podem mudar de uma versão para outra. Os recursos que o README marca como prontos funcionam e têm testes.

## O luna executa o meu código Lua 5.1?

Sim. O luna roda o Lua 5.1.5, então código escrito para o Lua 5.1 roda no `luna run` e nos binários. O Lua 5.1 não tem operadores de bits nem inteiros de 64 bits. [`@std.bit`] e [`@std.int64`] os oferecem.

## O luna tem um gerenciador de pacotes?

Não. O `luna add` e o `luna tidy` ainda não estão implementados. Os módulos próprios de um projeto são arquivos Lua dentro do projeto. A biblioteca padrão, @std, já vem embutida.

## Onde o luna guarda o seu cache?

O luna usa `LUNA_CACHE_DIR` quando essa variável está definida. Caso contrário, usa `$XDG_CACHE_HOME/luna` e, depois, `$HOME/.cache/luna`. Veja [Variáveis de ambiente](../reference/environment.md).

## Onde encontro o significado de uma mensagem?

Execute `luna --explain` com o código que aparece na mensagem, como `luna --explain E0299`. Veja [Códigos de erro e de lint](../reference/codes.md).

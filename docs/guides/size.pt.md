---
title: Deixar o binário menor
order: 90
---

# Deixar o binário menor

Um binário contém o runtime do Lua, os módulos que o programa carrega e os módulos do `@std` que ele requer. Este guia mostra como deixar o binário menor, e o que o torna maior.

## Otimizar para o tamanho

Passe `-O size` para `luna build`. Ele otimiza o código C para o tamanho e remove o código que o binário não usa:

```sh
luna build app.lua -O size
```

O padrão, `-O speed`, gera um binário que roda mais rápido e um pouco maior. `-O debug` mantém tudo, e é o maior. Veja [Alvos e modos de otimização](../reference/targets.md).

## Comparar os tamanhos

Estes tamanhos vêm desta versão do luna, compilada para `linux/amd64`. Um programa que imprime uma linha, e programas que requerem um módulo do `@std`:

| Programa | `-O speed` | `-O size` |
|---|---|---|
| `print("hello")` | 271.672 bytes | 234.712 bytes |
| requer `@std.json` | 308.312 bytes | 266.296 bytes |
| requer `@std.markdown` | 783.672 bytes | 694.808 bytes |
| requer `@std.regex` | 973.240 bytes | 796.856 bytes |

Os tamanhos mudam entre versões do luna. Meça o seu programa com `ls -l` depois de cada compilação.

## Requerer apenas o que você usa

O luna liga um módulo da biblioteca padrão apenas quando o programa o requer por um nome literal, como `require("@std.regex")`. Um módulo que o programa nunca requer não acrescenta nada ao binário. Um módulo com uma biblioteca grande, como [`@std.regex`] ou [`@std.markdown`], acrescenta mais. Se você precisa de apenas uma função, considere um módulo com menos código.

## Manter as informações de depuração fora

`-O speed` e `-O size` removem os símbolos e as funções não usadas. Os números de linha do código Lua permanecem, então um traceback ainda aponta as linhas. Use `-O debug` apenas quando precisar das informações de depuração do código C.

## O que pode dar errado

- `-O size` gera um binário que não é mais rápido. Use `-O speed` quando o programa faz trabalho pesado, e meça as duas opções.
- Um módulo que o programa requer por meio de uma variável não é encontrado por `luna build`, então não é ligado. Use um nome literal no `require`.

## Veja também

- [Alvos e modos de otimização](../reference/targets.md): o que cada modo muda.
- [Embutir arquivos no binário](embed.md): os arquivos que entram em um binário.

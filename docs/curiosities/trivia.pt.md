---
title: Fatos curiosos
order: 50
---

# Fatos curiosos

Estes fatos são pequenos, e cada um é verdadeiro para o luna hoje. Eles estão reunidos aqui para que você os encontre quando precisar.

## A versão

`luna --version` imprime `luna 0.1.0 creciente (3f9c2a1)`: a versão para a qual se trabalha, `creciente` (como a lua) para um build de um commit que não é um release, e o commit. Um release imprime só `luna 0.1.0 (3f9c2a1)`. `luna version` imprime a mesma linha e `luna version --verbose` todos os campos: o commit, as versões de Lua e de LLVM, o target e a API do backend (a interface entre as duas camadas do luna).

## Nomes das ferramentas

Um link simbólico chamado `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` ou `readelf` faz o luna agir como essa ferramenta. O link basta. O luna encontra os seus próprios arquivos a partir da localização real dele, então o link pode ficar em qualquer diretório:

```sh
ln -s "$PWD/luna" ~/.local/bin/cc
cc --version
```

```text
Alpine clang version 22.1.3
```

## Autocompletar no shell

`luna completion bash`, `luna completion zsh` e `luna completion fish` imprimem um script de autocompletar para cada shell. Grave-o no lugar onde o seu shell procura os autocompletares, e o shell completa os comandos e as flags do luna.

## Idiomas

A ajuda e as mensagens do luna seguem a variável `LUNA_LANG`. O valor `es` dá espanhol, e `fr`, `it`, `pt`, `ro` e `ca` também estão disponíveis. A linha de versão não é traduzida:

```sh
LUNA_LANG=es luna help run
```

```text
Ejecuta un script Lua, o la entrada del proyecto
```

## Explicações aceitam nomes e códigos

`luna --explain` aceita um código de erro, como `E0201`, e aceita o nome do código, como `call-nil`. Os dois dão a mesma explicação.

## Os argumentos do script

Em um script, `arg[0]` é o nome que você digitou, e `arg[1]` e os seguintes são os argumentos. Os mesmos valores chegam por `...` no bloco principal. Um script executado com `luna run digest.lua access.log` vê `digest.lua` como `arg[0]` e `access.log` como `arg[1]`.

## Exemplos em comentários são testes

O `luna test` também executa os exemplos nos comentários de documentação dos seus módulos. Um comentário que mostra `greet.hello("Luna") --> "Hello, Luna!"` é verificado em toda execução. [Seu primeiro projeto](../start/project.md) mostra um deles como teste aprovado.

## Nomes do Lua 5.1 que ainda existem

`unpack` é uma função global no luna, como no Lua 5.1, e `table.unpack` não existe. As funções obsoletas `table.getn` e `math.mod` ainda existem. No seu código, escreva `#` no lugar de `table.getn`, e `math.fmod` no lugar de `math.mod`.

## O executável é grande de propósito

O arquivo `luna` tem cerca de 257 MiB, porque o compilador está dentro dele. [Um binário](../concepts/binary.md) explica essa escolha.

Veja também: [Armadilhas do Lua 5.1](../tour/gotchas.md), com as diferenças que mais importam.

---
title: Projetos e raízes
order: 30
---

# Projetos e raízes

Um projeto é um diretório com um arquivo `Luna.toml`. Sua raiz é o diretório mais próximo com esse arquivo, procurando a partir do diretório do ponto de entrada. Se nenhum arquivo desses existir acima do ponto de entrada, a raiz é o próprio diretório do ponto de entrada.

A raiz decide três coisas: onde o luna procura os seus módulos, quais configurações valem e como os nomes dos arquivos aparecem nas mensagens.

## Encontrar a raiz

O luna encontra a raiz a partir do ponto de entrada, e não do seu diretório de trabalho. Assim, `luna run` dá o mesmo resultado a partir da raiz do projeto e de qualquer diretório dentro dele. Em um projeto criado pelo `luna init`, o ponto de entrada é `src/main.lua`. Aqui está um erro em `src/greet.lua`, executado a partir da raiz:

```sh
luna run
```

```text
error[E0299]: no name given
  --> src/greet.lua:4
   |
 4 |   error("no name given")
   |   ^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: `luna --explain E0299`
stack traceback:
	[C]: in function 'error'
	src/greet.lua:4: in function 'hello'
	src/main.lua:2: in main chunk
```

Execute a partir de `src` com `cd src && luna run`, e a mensagem indica o mesmo arquivo: `src/greet.lua:4`.

## Encontrar módulos

O `luna run` procura um módulo em dois lugares: o diretório do ponto de entrada e o diretório `lib/` dele. Um nome com ponto é um caminho de diretórios, então `require("util.text")` carrega `util/text.lua`. Os caminhos de busca vêm do ponto de entrada, e não do seu diretório de trabalho.

O `luna test` acrescenta o diretório do ponto de entrada ao caminho de busca de cada arquivo de teste. É por isso que um teste em `tests/` pode fazer `require("greet")` e carregar `src/greet.lua`.

## Por que os nomes de arquivo são relativos à raiz

Uma mensagem indica um arquivo como `src/greet.lua`, relativo à raiz, e não com um caminho absoluto. Duas coisas dependem disso:

- O mesmo texto de erro aparece a partir de qualquer diretório. O seu editor, o seu terminal e um job de integração contínua veem a mesma mensagem.
- O `luna build` grava os nomes dos arquivos dentro do binário. Como os nomes são relativos à raiz, duas cópias de um projeto em diretórios diferentes geram os mesmos bytes. [Um binário](binary.md) explica por que isso importa.

A alternativa é o caminho completo que o sistema operacional fornece. Ele é mais exato, mas muda conforme o diretório onde o projeto está.

## Configurações

O luna lê as configurações do `Luna.toml` da raiz. Cada seção desse arquivo tem a sua entrada na [referência](../reference/toml.md).

Veja também: [Seu primeiro projeto](../start/project.md), com os arquivos que o `luna init` cria.

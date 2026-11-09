---
title: Códigos de erro
order: 50
---

# Códigos de erro

Toda mensagem que o luna imprime tem um código, como `E0201`. O código indica o tipo do problema, e permanece o mesmo de uma versão para a outra. Consulte um código com `luna --explain`. Ele mostra o que o código significa, um exemplo e a correção:

```sh
luna --explain E0201
```

```text
E0201 call-nil: a call of a variable that holds nil
```

O código também tem um nome, aqui `call-nil`. O `luna --explain` aceita tanto o código quanto o nome.

## Três tipos de código

- **E** é um erro. O luna para, e o programa não roda ou não termina. `E0102` é um erro de sintaxe. `E0204` é a chamada de um campo que contém `nil`.
- **W** é um aviso que o próprio luna emite, por exemplo sobre os lints de um programa na hora da compilação. `W0401` é um deles.
- **L** é um lint. Os lints vêm do `luna lint`, que verifica o seu código antes de ele rodar. Cada lint pertence a um grupo, e o grupo define o nível padrão.

Os códigos E são agrupados pela parte do luna a que se referem. `E00` cobre arquivos e processos. `E01` cobre a sintaxe do Lua. `E02` cobre erros de execução. `E03` cobre módulos, `E04` o `luna build`, `E05` o `@std.embed`, `E06` os projetos, `E07` a linha de comando, `E08` o `luna test` e `E09` o `luna fmt`.

## Grupos e níveis de lint

Os grupos de lint são os do Clippy, e cada um tem um nível padrão:

| Grupo | Nível padrão | O que encontra |
|---|---|---|
| `correctness` | deny | Código errado. Ele falha em tempo de execução, ou não faz o que diz. |
| `suspicious` | warn | Código que provavelmente está errado. |
| `style` | warn | Código que funciona, mas é difícil de ler. |
| `complexity` | warn | Código mais complicado do que precisa ser. |
| `perf` | warn | Código que faz mais trabalho do que precisa. |
| `pedantic` | allow | Regras rígidas que vêm desligadas por padrão. |
| `annotations` | warn | Anotações do LuaLS erradas ou ausentes. |
| `doc` | warn | Problemas de documentação, como um link para um nome que não existe. |

Um nível é `allow`, `warn` ou `deny`. `deny` transforma o lint em erro. Mude um nível em `[lint.levels]` do `Luna.toml`, ou na linha de comando com `-A` (allow), `-W` (warn) e `-D` (deny). O comando `luna lint -D warnings` transforma cada aviso em erro, o que serve bem a um job de integração contínua.

## Erros interrompem a compilação

O `luna build` recusa um programa que tenha um lint de nível erro. Ele informa o lint e o código, e não compila nada:

```text
error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

A opção `--no-lint` compila o programa mesmo assim. Use-a só quando souber que o lint não se aplica.

## Por que códigos

Uma mensagem com código pode ser consultada, ligada à documentação e mantida estável. O texto de um código pode melhorar em uma versão futura, mas o seu significado não muda. Para listar todos os códigos e lints, leia a [referência de códigos](../reference/codes.md). Para listar os lints e seus níveis, execute `luna lint --list`.

Veja também: [Seu primeiro programa](../start/hello.md), onde você lê um erro e o explica.

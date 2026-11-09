---
title: Códigos de erro e de lint
order: 50
---

# Códigos de erro e de lint

Toda mensagem que o luna imprime tem um código, como `E0299` ou `L1002`. Um código mantém o seu significado para sempre. Um nome, como `unchecked-result`, designa a mesma coisa, e o luna o aceita onde aceitaria um código.

## Os três tipos

| Prefixo | Tipo | Significado |
|---|---|---|
| `E` | Erro | O luna para. |
| `W` | Aviso | O luna relata e continua. |
| `L` | Lint | Encontrado pelo linter do `luna lint`. O seu nível diz se é um erro, um aviso ou se fica em silêncio. |

O número tem quatro dígitos. O primeiro dígito agrupa os códigos de uma área. Por exemplo, `E0201` a `E0299` são os erros de um programa em execução, e `L1000` a `L1054` são os lints do grupo de correção.

## Níveis de lint

Um lint tem um de três níveis: `allow` (silencioso), `warn` (um aviso) ou `deny` (um erro, que faz o `luna lint` terminar com `1`). Cada grupo tem um nível padrão:

| Grupo | Nível padrão | O que encontra |
|---|---|---|
| `correctness` | `deny` | Código que falha ou se comporta mal em tempo de execução. |
| `suspicious` | `warn` | Código que provavelmente está errado. |
| `style` | `warn` | Código que funciona, mas se lê mal. |
| `complexity` | `warn` | Código que pode ser mais simples. |
| `perf` | `warn` | Código lento sem motivo. |
| `pedantic` | `allow` | Verificações rigorosas que a maioria dos códigos não precisa. |
| `annotations` | `warn` | Erros nas anotações `---@`. |
| `doc` | `warn` | Problemas nos comentários de documentação e nos guias. |

Mude um nível na tabela [`[lint.levels]`](toml.md), ou com `-A`, `-W` e `-D` na linha de comando. Veja [Configure o linter](../guides/lint.md).

## Consulte um código

Rode `luna --explain` com um código ou um nome. Ele imprime o que o código significa, um exemplo e a correção:

```sh
luna --explain E0299
```

```text
E0299 error-raised: an error the program raised itself (`error(...)`)

The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.
...

```

A explicação de um lint funciona da mesma forma. Com o seu nome:

```sh
luna --explain unchecked-result
```

```text
L2050 unchecked-result: the `nil, message, code` of an @std function is dropped

@std functions that can fail return `nil, message, code`
(internals/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.
...
```

Para listar todos os lints com o seu grupo e o seu nível padrão, rode `luna lint --list`. A lista completa de códigos, com um exemplo e uma correção para cada um, está em `internals/errors.md` no repositório.

## Veja também

- [Solução de problemas](../help/troubleshooting.md): as mensagens que você mais provavelmente verá, e o que fazer com elas.
- [O comando luna](cli.md): as opções de `luna lint` e de `luna --explain`.

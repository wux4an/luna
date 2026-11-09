---
title: Criando programas
order: 110
---

# Criando programas

Estes módulos ajudam você a criar programas completos: as suas linhas de comando, a sua saída, as suas traduções, os seus testes, os seus benchmarks e os seus arquivos.

| Módulo | Para que serve |
|---|---|
| [`@std.cli`] | Programas de linha de comando com opções, comandos, ajuda e perguntas. |
| [`@std.log`] | Logs com níveis e campos, como texto ou JSON. |
| [`@std.color`] | Cores e estilos para a saída do terminal. |
| [`@std.tty`] | Terminais: o cursor, o tamanho da tela e as teclas que uma pessoa pressiona. |
| [`@std.i18n`] | Mensagens traduzidas, com as formas do plural de cada idioma. |
| [`@std.test`] | Testes com grupos, casos, snapshots, espiões e tempo falso. |
| [`@std.bench`] | Benchmarks que relatam o tempo e a taxa de cada função. |
| [`@std.embed`] | Arquivos que o `luna build` coloca dentro de um binário. |
| [`@std.cc`] | Roda os compiladores C e C++ do luna a partir de um script, com `luna run`. |

## Veja também

- [Escreva um app de linha de comando](../guides/commands.md): `@std.cli` na prática.
- [Organize e filtre testes](../guides/tests.md): `@std.test` na prática.
- [Traduza um programa](../guides/translate.md): `@std.i18n` na prática.

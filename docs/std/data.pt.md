---
title: Tabelas e iteração
order: 40
---

# Tabelas e iteração

Estes módulos trabalham com os valores que um programa guarda: tabelas, sequências, iteradores, números e identificadores.

| Módulo | Para que serve |
|---|---|
| [`@std.tablex`] | Funções auxiliares para tabelas: copiar, mesclar, filtrar, encontrar, contar e comparar. |
| [`@std.iter`] | Iteradores sobre intervalos, strings, tabelas e listas, e as suas cadeias. |
| [`@std.collections`] | Mapas ordenados, conjuntos, filas, heaps, contadores e um cache LRU. |
| [`@std.class`] | Classes com herança, e verificações da classe de um objeto. |
| [`@std.math`] | Matemática além da biblioteca math do Lua: limitação, interpolação e funções de inteiros. |
| [`@std.random`] | Números aleatórios: um gerador com semente para testes, e um seguro para segredos. |
| [`@std.uuid`] | UUIDs, ULIDs e identificadores ordenados pelo tempo. |

Use [`tablex.copy`] para copiar uma tabela antes, assim uma função altera a sua própria cópia, e não a tabela de quem a chamou.

## Veja também

- [Organize e filtre testes](../guides/tests.md): tabelas de casos em testes.
- [Faça hash de senhas e criptografe dados](../guides/secrets.md): valores aleatórios que um atacante não consegue adivinhar.

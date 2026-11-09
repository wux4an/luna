---
title: Construa um programa real
order: 30
---

# Construa um programa real

Cada projeto desta seção é um programa completo. Cada um combina vários módulos padrão, testa o seu código e gera um binário.

1. [Um comando de tarefas](todo.md) guarda uma lista em um arquivo. Ele usa [`@std.cli`], [`@std.fs`] e [`@std.json`], e tem um teste para o armazenamento.
2. [Um encurtador de links](shortener.md) é um servidor web com um banco de dados. Ele usa [`@std.http`] e [`@std.sql`]. Seus testes rodam sem rede, e ele gera um binário para um servidor arm64.
3. [Um resumo de logs](digest.md) é um script que lê um log de acesso web e grava um relatório. Ele usa [`@std.regex`], [`@std.datetime`], [`@std.csv`] e [`@std.template`], e não precisa de projeto.

Termine antes o [Seu primeiro projeto](../start/project.md). Os projetos usam `luna init`, `luna run`, `luna test` e `luna build` sem explicá-los.

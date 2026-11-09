---
title: Arquivos e sistema
order: 10
---

# Arquivos e sistema

Estes módulos trabalham com os caminhos, arquivos, ambiente e processos da máquina. São os que um programa precisa primeiro: a maioria das ferramentas de linha de comando usa todos eles.

| Módulo | Para que serve |
|---|---|
| [`@std.path`] | Une, divide e limpa caminhos como texto. Não lê o disco. |
| [`@std.fs`] | Lê, escreve, lista, copia e vigia arquivos e diretórios. |
| [`@std.env`] | Lê e define variáveis de ambiente, e encontra os diretórios pessoal, de cache, de configuração e temporários. |
| [`@std.process`] | Roda outros programas, lê a sua saída e conversa com eles enquanto rodam. |
| [`@std.time`] | A hora atual, o relógio monotônico, durações e pausas. |
| [`@std.signal`] | Trata os sinais que o sistema envia, como `INT` do Ctrl-C. |
| [`@std.tty`] | Terminais: cores, cursor, tamanho da tela e as teclas que uma pessoa pressiona. |

Cada função que pode falhar retorna `nil`, uma mensagem e um código. [`fs.exists`] segue os links, então retorna falso para um link quebrado.

## Veja também

- [Leia, escreva e vigie arquivos](../guides/files.md): arquivos na prática.
- [Rode outros programas](../guides/processes.md): processos na prática.
- [Reinicie a cada salvamento](../guides/watch.md): o vigia de `luna run --watch`.

---
title: Texto e bytes
order: 30
---

# Texto e bytes

Estes módulos trabalham com os caracteres e os bytes de uma string. Um texto é uma string em UTF-8, e bytes são dados binários em uma string. O Lua 5.1 conta bytes, então os módulos aqui contam caracteres onde isso importa.

| Módulo | Para que serve |
|---|---|
| [`@std.text`] | Remove espaços, divide, preenche, quebra e muda a caixa de um texto. |
| [`@std.fmt`] | Formata números, tamanhos, tabelas e formas do plural para as pessoas. |
| [`@std.utf8`] | Textos UTF-8: caracteres, comprimentos, caixa, normalização e largura. |
| [`@std.encoding`] | Base64, base32, base58, hex, percent e outras codificações de bytes. |
| [`@std.bytes`] | Dados binários: montar, ler, dividir e empacotar bytes. |
| [`@std.bit`] | Operações de bits sobre inteiros. |
| [`@std.int64`] | Inteiros de 64 bits, que um número Lua não guarda com exatidão. |
| [`@std.pattern`] | Globs de nomes de arquivo, como `*.lua` e `**`. |
| [`@std.regex`] | Expressões regulares com PCRE2 e o seu JIT. |
| [`@std.peg`] | Analisadores construídos a partir de regras, com LPeg. |
| [`@std.shlex`] | Divide e junta linhas de comando como um shell as lê. |
| [`@std.template`] | Templates de texto e HTML, com saída escapada. |
| [`@std.url`] | URLs como o padrão WHATWG as analisa, com strings de consulta. |
| [`@std.mime`] | O tipo MIME de um nome de arquivo, e as extensões de um tipo. |
| [`@std.semver`] | Versões semânticas: analisar, comparar e casar intervalos. |

## Veja também

- [Analise textos](../guides/parsing.md): como escolher entre as ferramentas de casamento.
- [Renderize texto e HTML](../guides/templates.md): templates na prática.

---
title: Formatos de dados
order: 20
---

# Formatos de dados

Estes módulos leem e escrevem os formatos que os programas trocam e guardam. Cada um lê um texto e o transforma em valores Lua, e escreve valores Lua de volta como texto.

| Módulo | Para que serve |
|---|---|
| [`@std.json`] | JSON, com JSON Lines e inteiros exatos. |
| [`@std.toml`] | Documentos TOML, como os usados em arquivos de configuração. |
| [`@std.yaml`] | Documentos YAML, com o esquema central do YAML 1.2. |
| [`@std.xml`] | Documentos XML: analisar, escrever e encontrar elementos. |
| [`@std.ini`] | Arquivos INI, com as suas seções e chaves. |
| [`@std.csv`] | Linhas e registros CSV, com uma linha de cabeçalho. |
| [`@std.dotenv`] | Arquivos `.env` com linhas `NAME=value`. |
| [`@std.serialize`] | Valores Lua como código-fonte Lua, e de volta, em uma ordem determinística. |
| [`@std.schema`] | Verifica se um valor tem a forma que uma descrição indica. |
| [`@std.markdown`] | Markdown como árvore de sintaxe ou como HTML, com front matter. |
| [`@std.html`] | Analisa HTML como um navegador faz, e escapa texto para uma página HTML. |

Decodificar um texto que não é válido retorna `nil`, uma mensagem e um código. Codificar um valor que o formato não consegue representar lança um erro. Por exemplo, [`json.encode`] recusa `math.huge`, porque o JSON não tem infinito.

## Veja também

- [Leia arquivos de configuração](../guides/settings.md): leitura de arquivos TOML, YAML, JSON e `.env`.
- [Analise textos](../guides/parsing.md): leitura de CSV e Markdown.

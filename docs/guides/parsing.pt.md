---
title: Analisar texto
order: 200
---

# Analisar texto

O luna tem quatro ferramentas para casar texto, e cada uma serve a um trabalho diferente. As funções de string do Lua casam padrões simples. [`@std.pattern`] casa globs de nomes de arquivo. [`@std.regex`] executa expressões regulares com PCRE2. [`@std.peg`] constrói analisadores a partir de regras. Para dados em um formato conhecido, [`@std.csv`] e [`@std.markdown`] analisam documentos inteiros. Este guia mostra cada uma com um exemplo curto.

## Casar padrões simples com funções de string

`string.match` e `string.gsub` do Lua leem um padrão simples. Um padrão Lua não é uma expressão regular: não tem alternativas, e `%` escapa seus caracteres mágicos:

```lua
local key, value = ("timeout=30"):match("(%w+)=(%w+)")
key --> "timeout"
value --> "30"
```

Use as funções do Lua para formas curtas e fixas, como uma chave e um valor. Use [`@std.regex`] para alternativas, partes opcionais e classes Unicode.

## Casar nomes de arquivo com globs

[`pattern.match`] informa se um caminho casa com um glob. `*` casa com quaisquer caracteres em um único nome, `**` casa com qualquer número de diretórios, e `{a,b}` casa com uma das alternativas:

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.lua", "src/lib/json.lua") --> true
pattern.match("*.{md,txt}", "notes.txt") --> true
pattern.match("*.lua", "docs/index.md") --> false
```

[`pattern.filter`] mantém os nomes de uma lista que casam. As mesmas regras de glob valem para [`fs.glob`] e para [`@std.embed`].

## Encontrar texto com expressão regular

[`regex.test`] informa se o padrão casa. [`regex.match`] retorna a primeira ocorrência. O índice `0` guarda a ocorrência inteira, os grupos ficam em `1` e acima, e um grupo nomeado também fica sob o seu nome:

```lua
local regex = require("@std.regex")

regex.test("\\d+", "order 66") --> true

local m = regex.match("(?<id>\\d+)-(\\d+)", "pages 10-12")
m[0] --> "10-12"
m.id --> "10"
m[2] --> "12"
```

[`regex.compile`] analisa um padrão uma vez e retorna um objeto com os mesmos métodos. Guarde o objeto quando o programa usa o padrão muitas vezes. [`regex.gsub`] substitui as ocorrências, e a substituição pode ser uma função que recebe cada ocorrência:

```lua
local regex = require("@std.regex")

local digits = regex.compile("\\d+")
local result, count = digits:gsub("a1 b22 c333", function(m)
  return tostring(#m[0])
end)
result --> "a1 b2 c3"
count --> 3
```

## Construir um analisador a partir de regras

[`@std.peg`] é o LPeg, uma biblioteca de expressões de análise. Uma regra é um valor, e regras se combinam com `*` (em sequência), `+` (como escolha) e `^` (como repetição). `peg.C` captura o texto que uma regra casa:

```lua
local peg = require("@std.peg")

local digits = peg.R("09") ^ 1
local pair = peg.C(digits) * "=" * peg.C(digits)

local key, value = pair:match("12=34")
key --> "12"
value --> "34"
```

## Ler CSV

[`csv.decode`] retorna as linhas de um texto CSV como listas. Com `header = true`, a primeira linha dá nome aos campos, e cada linha vira uma tabela com esses nomes:

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode("name,city\nAna,Madrid\nBo,\"Porto, PT\"\n", { header = true }))
rows[1].name --> "Ana"
rows[2].city --> "Porto, PT"
```

[`csv.encode`] faz o caminho inverso. Ele põe aspas em um campo que tenha vírgula, aspas ou quebra de linha.

## Ler Markdown

[`markdown.to_html`] converte Markdown em HTML. [`markdown.parse`] retorna uma árvore de sintaxe, que você pode alterar antes de renderizar:

```lua
local markdown = require("@std.markdown")

markdown.to_html("# Title\n\nSome *text*.\n") --> "<h1>Title</h1>\n<p>Some <em>text</em>.</p>\n"
```

## O que pode dar errado

- Um padrão Lua que você esperava que funcionasse como expressão regular casa menos do que você quer. Mude para [`@std.regex`].
- [`regex.match`] gera um erro para um padrão inválido quando você chama a função do módulo. Compile o padrão com [`regex.compile`] para verificá-lo antes, e leia a mensagem.
- Um campo entre aspas que não é fechado resulta em `nil`, uma mensagem e o código `invalid`. Uma aspa dentro de um campo entre aspas se escreve duas vezes, como em `"say ""hi"""`.

## Veja também

- [Ler arquivos de configuração](settings.md): os formatos estruturados que o luna lê.
- [Renderizar texto e HTML](templates.md): o caminho contrário, de dados para texto.

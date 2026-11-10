---
title: Strings e padrões
order: 60
---

# Strings e padrões

Ao final desta página você sabe usar o módulo `string`, formatar texto e buscar e substituir com padrões do Lua. Strings têm uma metatabela, então `s:upper()` é o mesmo que `string.upper(s)`. Um literal precisa de parênteses: `("ab"):rep(3)`.

## Funções básicas

As posições começam em 1, e uma posição negativa conta a partir do fim. `sub(i, j)` inclui os dois extremos:

```lua
local s = "hello"
s:sub(2, 4) --> "ell"
s:sub(-3) --> "llo"
s:upper() --> "HELLO"
s:reverse() --> "olleh"
("ab"):rep(3) --> "ababab"
("abc"):byte(1, -1) --> 97, 98, 99
string.char(72, 105) --> "Hi"
```

## Formatação

`string.format` funciona como o `printf` do C. `%d` corta a parte fracionária. `%s` aceita strings e números, e gera um erro para `nil` e tabelas, então envolva-os em `tostring`. `%q` escreve uma string como código Lua:

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%q"):format('say "hi"') --> '"say \\"hi\\""'
("%s"):format(nil) --> error: string expected, got nil
```

## Encontrando texto

`find(pattern, init, plain)` retorna a primeira e a última posição da primeira ocorrência, ou `nil`. Com `plain` verdadeiro, não lê padrões. `match` retorna o texto encontrado, ou as capturas:

```lua
("hello world"):find("wor") --> 7, 9
("a.b"):find(".", 1, true) --> 2, 2
("config.toml"):match("%.(%w+)$") --> "toml"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Classes de caracteres

| Classe | Casa com | Complemento |
|---|---|---|
| `.` | qualquer caractere | |
| `%a` | letra | `%A` |
| `%d` | dígito | `%D` |
| `%l` `%u` | letra minúscula, maiúscula | `%L` `%U` |
| `%s` | espaço em branco | `%S` |
| `%w` | letra ou dígito | `%W` |
| `%p` | pontuação | `%P` |
| `%c` | caractere de controle | `%C` |
| `%x` | dígito hexadecimal | `%X` |

`%` antes de um caractere que não é letra casa com esse caractere: `%.` é um ponto, `%%` um sinal de porcentagem. Um conjunto `[...]` casa com um dos caracteres listados, com intervalos e classes. `[^...]` casa com qualquer outro caractere:

```lua
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
```

## Repetição, âncoras e capturas

Um quantificador se aplica a uma classe ou a um conjunto, nunca a um grupo: `*` (zero ou mais), `+` (uma ou mais), `-` (zero ou mais, o menor número possível) e `?` (zero ou uma). `^` ancora no início e `$` no fim. `()` captura, e `()` vazio captura uma posição:

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("hello"):match("()ll()") --> 3, 5
```

Mais dois itens: `%bxy` casa com um par balanceado, e `%f[set]` é uma fronteira, o lugar em que o caractere anterior não está em `set` e o seguinte está (funciona no Lua 5.1, mas o manual não o documenta):

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Iterar e substituir

`gmatch` retorna um iterador sobre as ocorrências (as capturas, ou a ocorrência inteira). `gsub(pattern, replacement, max)` retorna a string e o número de substituições. Numa string de substituição, `%1` a `%9` inserem capturas, `%0` a ocorrência inteira e `%%` um sinal de porcentagem. Uma tabela é consultada com a primeira captura, e uma função é chamada com as capturas; `nil` ou `false` mantêm a ocorrência:

```lua
local found = {}
for key, value in ("a=1, b=2"):gmatch("(%w+)=(%w+)") do
  found[#found + 1] = key .. ":" .. value
end
table.concat(found, " ") --> "a:1 b:2"

("hello world"):gsub("(%w+) (%w+)", "%2 %1") --> "world hello", 1
("$name is $age"):gsub("%$(%w+)", {name = "ada", age = 36}) --> "ada is 36", 2
("a1b2"):gsub("%d", function(d) return d * 2 end) --> "a2b4", 2
```

## Padrões não são expressões regulares

Padrões não têm alternância, nem grupos repetidos, nem `{n,m}`. Um `|` é um caractere comum:

```lua
("dog"):find("cat|dog") --> nil
```

Para expressões regulares, use [`@std.regex`](../std/text.md) (PCRE2). Para gramáticas, use [`@std.peg`](../std/text.md).

## Montando uma string longa

Cada `..` copia os dois lados, então acrescentar em um laço fica lento. Junte os pedaços numa tabela e una tudo de uma vez:

```lua
local lines = {}
for i = 1, 3 do lines[#lines + 1] = ("line %d"):format(i) end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Próximo: [Erros](errors.md).

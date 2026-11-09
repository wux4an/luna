---
title: Armadilhas do Lua 5.1
order: 90
---

# Armadilhas do Lua 5.1

Estas são as diferenças em relação a outras linguagens, e em relação a versões mais recentes do Lua, que mais custam tempo às pessoas. Cada uma tem um exemplo. A maioria vem do próprio Lua 5.1, não do luna.

## As listas começam em 1

O primeiro elemento de uma lista fica no índice 1. O índice 0 é uma chave comum que não guarda nada:

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## O tamanho de uma tabela com buracos

`#` conta uma lista. Depois que você define o último elemento como `nil`, o tamanho diminui:

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

O Lua não define o tamanho de uma tabela com um `nil` no meio. O resultado pode ser qualquer fronteira da tabela: uma posição que tem um valor e é seguida por `nil`. Mantenha as listas sem buracos, ou guarde a contagem em um campo seu.

## Todo número é um double

Todos os números são valores de ponto flutuante de 64 bits. Inteiros acima de 2^53 perdem os últimos dígitos, e `print` mostra 14 dígitos:

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
```

Quando você precisar de inteiros exatos, use [`@std.int64`].

## Operadores de bits e divisão inteira não existem

O Lua 5.1 não tem os operadores `&`, `|`, `~`, `<<` ou `>>`, nem `//`. Use as funções de [`@std.bit`] para bits, e `math.floor(a / b)` para divisão inteira. Este programa usa `&`:

```sh
echo 'print(5 & 3)' > bits.lua
luna run bits.lua
```

```text
error[E0102]: ')' expected near '&'
  --> bits.lua:1:9
   |
 1 | print(5 & 3)
   |         ^
   |
   = note: `luna --explain E0102`
```

## goto e continue

O Lua 5.1 não tem o comando `goto` nem `continue`. `goto` é um nome comum, então `local goto = 1` é válido. Use um `if` em volta do resto do corpo do laço, como [Controle de fluxo e laços](control.md) mostra.

## Comparações entre números e strings

`==` entre um número e uma string é sempre `false`. Os operadores de ordem `<` e `<=` lançam um erro para esse par:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
```

Converta um dos lados antes, com `tonumber` ou `tostring`.

## Padrões não são expressões regulares

Os padrões de `string.find`, `match` e `gsub` têm classes como `%d` e `%a`. Eles não têm alternância, então `|` é um caractere comum:

```lua
string.find("dog", "cat|dog") --> nil
("a1b22"):match("%d+") --> "1"
```

Para expressões regulares, use [`@std.regex`], que é PCRE2.

## string.rep não recebe separador

O segundo argumento de `string.rep` é a quantidade. Um separador é ignorado sem aviso. Monte o texto unido com `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({ "ab", "ab", "ab" }, "-") --> "ab-ab-ab"
```

## Funções que não existem

Algumas funções de versões mais recentes do Lua faltam aqui, e algumas têm outros nomes:

| Lua mais recente | No Lua 5.1 | Use em seu lugar |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | nenhuma | `{...}` com `select("#", ...)` |
| biblioteca `utf8` | nenhuma | [`@std.utf8`] |
| `coroutine.close` | nenhuma | nenhuma: uma corrotina termina quando a sua função retorna |

## O metamétodo de tamanho funciona só para userdata

O Lua 5.1 ignora `__len` em uma tabela. O operador `#` ainda conta a parte de lista da tabela:

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## A diretiva %d corta a parte fracionária

`%d` formata um inteiro. A parte fracionária é cortada sem erro:

```lua
string.format("%d", 3.5) --> "3"
```

Use `%.2f` ou `%g` quando quiser a parte fracionária.

Próximo: [Projetos](../projects/index.md), onde você cria programas reais.

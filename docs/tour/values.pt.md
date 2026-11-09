---
title: Valores e strings
order: 10
---

# Valores e strings

O Lua tem oito tipos de valor. Você usa seis deles com mais frequência:

| Tipo | Exemplos |
|---|---|
| `nil` | o valor de uma variável ou campo que não tem nada dentro |
| `boolean` | `true`, `false` |
| `number` | `42`, `3.5`, `1e6`, `0xff` |
| `string` | `"text"`, `'text'`, `[[text]]` |
| `table` | `{1, 2, 3}`, `{name = "Ada"}` |
| `function` | `print`, `function(x) return x end` |

A função `type` informa qual tipo um valor tem:

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
```

## Números

O Lua 5.1 tem um só tipo de número. Cada número é um valor de ponto flutuante de 64 bits, então inteiros são exatos apenas até 2^53. A página [Armadilhas do Lua 5.1](gotchas.md) explica o que isso significa, e [`@std.int64`] oferece inteiros exatos.

```lua
42 / 8 --> 5.25
7 % 3 --> 1
2 ^ 10 --> 1024
1 / 3 .. "" --> "0.33333333333333"
```

## Strings

Uma string é uma sequência de bytes. Strings não mudam: cada operação retorna outra string. Junte strings com `..`:

```lua
"Lua " .. "5.1" --> "Lua 5.1"
"Lua " .. 5.1 --> "Lua 5.1"
("lua"):upper() --> "LUA"
("%s has %d items"):format("cart", 3) --> "cart has 3 items"
```

O operador `#` conta bytes, não caracteres. A letra `é` ocupa dois bytes em UTF-8, então `#"héllo"` é 6. Use [`@std.utf8`] para contar caracteres.

```lua
#"Lua" --> 3
#"héllo" --> 6
```

Uma string longa entre colchetes duplos não tem escapes. A barra invertida continua sendo barra invertida:

```lua
[[C:\temp]] --> "C:\\temp"
```

Para formatar números e textos, use `string.format`, ou o método `:format` de uma string:

```lua
string.format("%5.2f", 3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
```

## Conversões

O Lua converte uma string em número em operações aritméticas, e um número em string em `..`. As outras conversões são explícitas:

```lua
"10" + 5 --> 15
10 .. "" --> "10"
tostring(12.0) --> "12"
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
```

`tonumber` retorna `nil` quando o texto não é um número.

## Verdadeiro e falso

Só `nil` e `false` são falsos. Zero e a string vazia são verdadeiros. O operador `or` retorna o seu primeiro valor verdadeiro, então ele dá um padrão:

```lua
(0 and "zero is true") --> "zero is true"
(nil or "default") --> "default"
```

## Comparações

`==` compara valores do mesmo tipo. Uma string e um número nunca são iguais, mesmo quando parecem iguais:

```lua
"10" == 10 --> false
"abc" < "abd" --> true
```

Próximo: [Tabelas](tables.md).

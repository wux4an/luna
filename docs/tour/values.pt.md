---
title: Valores e tipos
order: 10
---

# Valores e tipos

Ao final desta página você conhece os tipos do Lua 5.1, o que conta como verdadeiro, como os números se comportam e como funcionam as strings.

## Os oito tipos

`type` retorna o nome do tipo de um valor. Uma variável não tem tipo: quem tem tipo é o seu valor.

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
type(coroutine.create(function() end)) --> "thread"
type(io.stdout) --> "userdata"
```

Um `thread` é uma corrotina, e `userdata` é um valor criado por código C, como um arquivo aberto.

## Nil e booleanos

`nil` é o valor de algo que não está presente: uma variável sem valor, um campo ausente ou um argumento que não foi passado. Só `nil` e `false` são falsos. Todos os outros valores são verdadeiros, inclusive `0` e a string vazia:

```lua
local config = {port = 8080}
config.host --> nil
(0 and "zero is true") --> "zero is true"
(("") and "empty is true") --> "empty is true"
```

## Números

O Lua 5.1 tem um único tipo de número: um número de ponto flutuante de 64 bits. Não existem inteiros. Números inteiros são exatos até 2^53. Escreva números em decimal, com expoente, ou em hexadecimal:

```lua
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
1e3 --> 1000
0xff --> 255
```

Dividir por zero não gera um erro. O resultado é infinito, ou `NaN` ("não é um número") no caso de `0/0`. `NaN` é o único valor que não é igual a si mesmo:

```lua
1 / 0 --> math.huge
0 / 0 ~= 0 / 0 --> true
```

## Strings

Uma string é uma sequência imutável de bytes. Nenhuma operação altera uma string: cada uma retorna outra string. `#` conta bytes, não caracteres:

```lua
#"Lua" --> 3
#"héllo" --> 6
```

A letra `é` ocupa dois bytes em UTF-8. Use [`@std.utf8`](../std/text.md) para contar caracteres.

Escreva uma string entre aspas simples ou duplas. Os escapes começam com uma barra invertida. `\65` é um valor de byte em decimal; o Lua 5.1 não tem `\x41` nem `\u{...}`:

```lua
"tab:\tend" --> "tab:\tend"
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
```

Uma string entre colchetes longos não tem escapes e pode ocupar várias linhas. O Lua descarta uma quebra de linha logo após o colchete de abertura. Acrescente sinais `=` quando o texto contiver `]]`:

```lua
[[C:\temp]] --> "C:\\temp"
[==[a]]b]==] --> "a]]b"
local poem = [[
first
second]]
poem --> "first\nsecond"
```

## Juntar e converter

`..` une strings. O Lua converte uma string em número numa operação aritmética, e um número em string no `..`. As comparações nunca convertem:

```lua
"Lua " .. 5.1 --> "Lua 5.1"
"10" + 5 --> 15
10 .. 20 --> "1020"
"10" == 10 --> false
```

`tostring` e `tonumber` convertem de propósito. `tonumber` retorna `nil` quando o texto não é um número. Um segundo argumento é a base, de 2 a 36:

```lua
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tostring(12.5) --> "12.5"
```

## Como os números aparecem

`tostring` usa 14 dígitos significativos e escreve números inteiros sem ponto decimal:

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1e15) --> "1e+15"
```

Próximo: [Variáveis, escopo e operadores](variables.md).

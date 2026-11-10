---
title: Variáveis, escopo e operadores
order: 20
---

# Variáveis, escopo e operadores

Ao final desta página você sabe onde uma variável vive, como funciona a atribuição e o que faz cada operador.

## Variáveis locais e globais

Uma variável é global, a menos que você a declare com `local`. Uma global fica na tabela `_G`. Uma local existe apenas no seu bloco e é mais rápida. Declare toda variável com `local`:

```lua
counter = 1
_G.counter --> 1
local limit = 10
_G.limit --> nil
```

## Blocos e ocultação

Uma local é visível desde a linha seguinte à sua declaração até o fim do seu bloco. Um bloco é o corpo de uma função, o corpo de um comando ou o código entre `do` e `end`. Uma local com o nome de uma variável externa a oculta essa variável:

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

Em `local name = name .. "!"`, o lado direito ainda se refere ao `name` externo.

## Atribuição múltipla

O Lua avalia todas as expressões da direita antes de atribuir, então uma troca não precisa de variável temporária. Valores que faltam são `nil`, e valores que sobram são descartados:

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
local first, second, third = 1, 2
third --> nil
```

A ordem das atribuições em si não é definida. Não escreva `i, t[i] = i + 1, 20`.

## Aritmética

Os operadores são `+`, `-`, `*`, `/`, `%`, `^` e `-` unário. Todos trabalham com doubles, e `/` nunca arredonda. O resto `a % b` é `a - math.floor(a / b) * b`, então ele tem o sinal de `b`:

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
```

## Comparação

`==` e `~=` nunca convertem tipos: valores de tipos diferentes são diferentes. Tabelas, funções e corrotinas são iguais apenas quando são o mesmo valor na memória. Os operadores de ordem funcionam com dois números ou duas strings e geram um erro para qualquer outro par:

```lua
1 == 1.0 --> true
{} == {} --> false
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Lógica: and, or, not

`and` e `or` param assim que o resultado é conhecido e retornam um dos seus operandos. `a and b` retorna `a` se `a` for falso, senão retorna `b`. `a or b` retorna `a` se `a` for verdadeiro, senão retorna `b`. `not` sempre retorna um booleano:

```lua
nil and 1 --> nil
false or "default" --> "default"
not 0 --> false
```

O idioma `x = x or default` define um valor padrão quando `x` é `nil` ou `false`. O operador condicional `cond and a or b` só funciona quando `a` é verdadeiro; se `a` for `nil` ou `false`, você recebe `b`:

```lua
local options
(options or {}).port --> nil
(true and "loud" or "quiet") --> "loud"
(true and false or "quiet") --> "quiet"
```

## Tamanho e concatenação

`#` é o tamanho de uma string em bytes ou de uma lista. `..` converte números; escreva um espaço depois de um número, porque `5..` é um número mal formado:

```lua
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

## Precedência

Da menor para a maior:

| Operadores | Associatividade |
|---|---|
| `or` | esquerda |
| `and` | esquerda |
| `<` `>` `<=` `>=` `~=` `==` | esquerda |
| `..` | direita |
| `+` `-` | esquerda |
| `*` `/` `%` | esquerda |
| `not` `#` `-` (unário) | esquerda |
| `^` | direita |

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
not 1 == 2 --> false
```

A última linha é `(not 1) == 2`. Use parênteses em caso de dúvida.

Próximo: [Tabelas](tables.md).

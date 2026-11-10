---
title: Armadilhas do Lua 5.1
order: 110
---

# Armadilhas do Lua 5.1

Ao final desta página você conhece as diferenças que mais custam tempo às pessoas: em relação a outras linguagens e em relação a versões posteriores do Lua. Cada armadilha tem a surpresa, um exemplo e a correção. A maioria vem do próprio Lua 5.1, não do luna.

## Listas começam em 1

O índice 0 é uma chave comum que não guarda nada. Percorra com `for i = 1, #t` e acrescente com `t[#t + 1] = value`. `#` é indefinido para uma lista com buracos: veja [Tabelas](tables.md).

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## Zero e a string vazia são verdadeiros

Só `nil` e `false` são falsos. Escreva a comparação que você quer: `if count == 0 then`.

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

## Diferente é ~=

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## Ponto não é dois-pontos

`s:upper()` passa `s` como primeiro argumento; `s.upper()` não passa nada.

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## Um erro de digitação cria uma global

Atribuir a um nome não declarado cria uma global, e ler um nome desses dá `nil`. Escreva `local` para toda variável. Para pegar o resto, dê a `_G` uma metatabela que gera um erro para um nome ausente (este bloco a remove no fim):

```lua
local total = 10
tota1 = total + 1
total --> 10

local ok, err = pcall(function()
  setmetatable(_G, {__index = function(_, name) error("undefined variable: " .. name, 2) end})
  return missing_name
end)
setmetatable(_G, nil)
err:match("undefined variable: missing_name") --> "undefined variable: missing_name"
```

## Todo número é um double

Inteiros acima de 2^53 perdem dígitos, `tostring` mostra 14, e frações decimais não são exatas. Escreva um número inteiro por completo com `%.0f`, compare floats com uma tolerância e use [`@std.int64`](../std/text.md) para inteiros exatos:

```lua
2^53 + 1 == 2^53 --> true
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## Divisão inteira e operadores de bits não existem

Não existem `//` nem `&`, `|`, `~`, `<<` ou `>>`, nem `goto` ou `continue` ([Controle de fluxo](control.md) tem as alternativas). Use `math.floor(a / b)` para divisão inteira e [`@std.bit`](../std/text.md) para bits. Este programa usa `&`:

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

```lua
math.floor(-7 / 2) --> -4
```

## Comparar números e strings

`==` entre um número e uma string é sempre `false`, e `<` gera um erro. Duas strings se comparam como texto. Converta com `tonumber` ou `tostring`.

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

## string.rep não recebe separador

Um terceiro argumento é ignorado sem aviso. Use `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## Nomes de versões posteriores estão ausentes

Ler um nome ausente dá `nil`, e chamá-lo gera um erro.

| Lua posterior | No Lua 5.1 | Use em vez disso |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | nenhum | `{n = select("#", ...), ...}` |
| módulo `utf8` | nenhum | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | nenhum | [`@std.int64`](../std/text.md) |
| `rawlen` | nenhum | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Módulos](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Alguns metamétodos não funcionam

`__len` é ignorado em tabelas, e não existe `__pairs`. Veja [Metatabelas e objetos](objects.md).

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

Próximo: [Projetos](../projects/index.md), onde você cria programas de verdade.

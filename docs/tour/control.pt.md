---
title: Controle de fluxo e laços
order: 40
---

# Controle de fluxo e laços

O Lua tem `if`, `while`, `repeat` e `for`. Todo bloco termina com `end`. A comparação "diferente de" se escreve `~=`, não `!=`.

## Condições

`if` roda o primeiro bloco cuja condição é verdadeira. Use `elseif` para mais casos e `else` para o resto:

```lua
local function grade(score)
  if score >= 90 then
    return "A"
  elseif score >= 80 then
    return "B"
  else
    return "C"
  end
end

grade(95) --> "A"
grade(81) --> "B"
grade(42) --> "C"
```

## While e repeat

`while` verifica a sua condição antes de cada passagem. `repeat` roda o seu corpo primeiro e verifica a condição depois. As variáveis locais do corpo de um `repeat` podem ser usadas na sua condição `until`:

```lua
local n, steps = 27, 0
while n ~= 1 do
  if n % 2 == 0 then n = n / 2 else n = 3 * n + 1 end
  steps = steps + 1
end
steps --> 111
```

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## For numérico

Um `for` numérico conta do primeiro valor até o último. O passo é opcional e vale 1 por padrão. A variável do laço existe apenas dentro dele:

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

## Saindo de um laço cedo

`break` sai do laço mais interno:

```lua
local found
for i = 1, 100 do
  if i * i > 50 then
    found = i
    break
  end
end
found --> 8
```

O Lua 5.1 não tem `continue` nem o comando `goto`. Para pular o resto do corpo de um laço, envolva o corpo em um `if`:

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

## Escolhendo um valor

`and` e `or` escolhem valores, além de verdade. O idioma `condição and a or b` dá `b` quando `a` é falso ou `nil`. Use-o apenas quando `a` nunca puder ser falso ou `nil`:

```lua
local n = 5
(n > 3 and "big" or "small") --> "big"
```

Próximo: [Erros](errors.md).

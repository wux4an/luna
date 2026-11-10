---
title: Controle de fluxo
order: 50
---

# Controle de fluxo

Ao final desta página você sabe desviar e repetir em todas as formas que o Lua 5.1 tem, escrever iteradores e sair de um laço antes do fim. Todo bloco termina com `end`, exceto `repeat`, que termina com `until`.

## Condições e while

`if` executa o primeiro bloco cuja condição é verdadeira. `while` verifica a condição antes de cada passagem:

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
grade(81) --> "B"

local n, steps = 27, 0
while n ~= 1 do
  if n % 2 == 0 then n = n / 2 else n = 3 * n + 1 end
  steps = steps + 1
end
steps --> 111
```

## Repeat until

`repeat` executa o corpo primeiro e termina quando a condição de `until` é verdadeira. A condição pode usar as locais do corpo:

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## for numérico

`for i = first, last, step` avalia suas três expressões uma vez. O passo é 1 por padrão e pode ser fracionário. A variável do laço é uma cópia local: alterá-la não muda a contagem, e ela não existe depois do laço. O laço não roda se `first` já passou de `last`:

```lua
local out = {}
for x = 0, 1, 0.25 do out[#out + 1] = x end
table.concat(out, " ") --> "0 0.25 0.5 0.75 1"

local seen = {}
for i = 1, 3 do
  seen[#seen + 1] = i
  i = i * 10
end
table.concat(seen, " ") --> "1 2 3"
```

## for genérico

`for k, v in explist do` avalia `explist` para três valores: uma função iteradora, um estado e um primeiro valor de controle. Cada passagem chama `iterator(state, control)`. O primeiro resultado é o próximo valor de controle, e o laço termina quando ele é `nil`. `pairs(t)` retorna `next, t, nil`.

Um iterador que não precisa de memória própria guarda tudo no estado e no valor de controle:

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

Uma closure pode guardar a posição:

```lua
local function words(text)
  local position = 1
  return function()
    local first, last = text:find("%a+", position)
    if not first then return nil end
    position = last + 1
    return text:sub(first, last)
  end
end

local out = {}
for word in words("one two three") do out[#out + 1] = word end
table.concat(out, ",") --> "one,two,three"
```

## Break e return

`break` sai do laço mais interno. No Lua 5.1, `break` e `return` precisam ser o último comando do seu bloco. Para usar um deles no meio, envolva-o em `do ... end`:

```lua
assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Pulando uma iteração

O Lua 5.1 não tem `continue` nem `goto`. Envolva o restante do corpo num `if`, ou aninhe o corpo em `repeat ... until true`, onde `break` funciona como `continue`:

```lua
local kept = {}
for _, name in ipairs({"ada", "", "alan", "grace"}) do
  repeat
    if name == "" then break end
    kept[#kept + 1] = name
  until true
end
table.concat(kept, ",") --> "ada,alan,grace"
```

Próximo: [Strings e padrões](strings.md).

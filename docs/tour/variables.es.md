---
title: Variables, ámbito y operadores
order: 20
---

# Variables, ámbito y operadores

Al terminar esta página sabrás dónde vive una variable, cómo funciona la asignación y qué hace cada operador.

## Variables locales y globales

Una variable es global a menos que la declares con `local`. Una global vive en la tabla `_G`. Una local vive solo en su bloque y es más rápida. Declara cada variable con `local`:

```lua
counter = 1
_G.counter --> 1
local limit = 10
_G.limit --> nil
```

## Bloques y ocultación

Una local es visible desde la línea siguiente a su declaración hasta el final de su bloque. Un bloque es el cuerpo de una función, el cuerpo de una sentencia o el código entre `do` y `end`. Una local con el mismo nombre que una variable exterior la oculta:

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

En `local name = name .. "!"`, el lado derecho sigue refiriéndose al `name` exterior.

## Asignación múltiple

Lua evalúa todas las expresiones de la derecha antes de asignar, así que un intercambio no necesita una variable temporal. Los valores que faltan son `nil`, y los valores sobrantes se descartan:

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
local first, second, third = 1, 2
third --> nil
```

El orden de las asignaciones en sí no está definido. No escribas `i, t[i] = i + 1, 20`.

## Aritmética

Los operadores son `+`, `-`, `*`, `/`, `%`, `^` y el `-` unario. Todos trabajan con dobles, y `/` nunca redondea. El resto `a % b` es `a - math.floor(a / b) * b`, así que tiene el signo de `b`:

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
```

## Comparación

`==` y `~=` nunca convierten tipos: valores de tipos distintos son distintos. Las tablas, las funciones y las corrutinas son iguales solo cuando son el mismo valor en memoria. Los operadores de orden funcionan con dos números o dos cadenas, y lanzan un error con cualquier otro par:

```lua
1 == 1.0 --> true
{} == {} --> false
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Lógica: and, or, not

`and` y `or` se detienen en cuanto se conoce el resultado, y devuelven uno de sus operandos. `a and b` devuelve `a` si `a` es falso, si no, `b`. `a or b` devuelve `a` si `a` es verdadero, si no, `b`. `not` siempre devuelve un booleano:

```lua
nil and 1 --> nil
false or "default" --> "default"
not 0 --> false
```

La forma habitual `x = x or default` pone un valor por defecto cuando `x` es `nil` o `false`. El operador ternario `cond and a or b` solo funciona cuando `a` es verdadero; si `a` es `nil` o `false`, obtienes `b`:

```lua
local options
(options or {}).port --> nil
(true and "loud" or "quiet") --> "loud"
(true and false or "quiet") --> "quiet"
```

## Longitud y concatenación

`#` es la longitud de una cadena en bytes o de una lista. `..` convierte números; deja un espacio después de un número, porque `5..` es un número mal formado:

```lua
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

## Precedencia

De menor a mayor:

| Operadores | Asociatividad |
|---|---|
| `or` | izquierda |
| `and` | izquierda |
| `<` `>` `<=` `>=` `~=` `==` | izquierda |
| `..` | derecha |
| `+` `-` | izquierda |
| `*` `/` `%` | izquierda |
| `not` `#` `-` (unario) | izquierda |
| `^` | derecha |

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
not 1 == 2 --> false
```

La última línea es `(not 1) == 2`. Usa paréntesis cuando tengas dudas.

Siguiente: [Tablas](tables.md).

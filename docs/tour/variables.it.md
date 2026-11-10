---
title: Variabili, ambito e operatori
order: 20
---

# Variabili, ambito e operatori

Alla fine di questa pagina sai dove vive una variabile, come funziona l'assegnamento e che cosa fa ogni operatore.

## Variabili locali e globali

Una variabile è globale a meno che non la dichiari con `local`. Una globale vive nella tabella `_G`. Una locale vive solo nel suo blocco ed è più veloce. Dichiara ogni variabile con `local`:

```lua
counter = 1
_G.counter --> 1
local limit = 10
_G.limit --> nil
```

## Blocchi e ombreggiatura

Una locale è visibile dalla riga successiva alla sua dichiarazione fino alla fine del suo blocco. Un blocco è il corpo di una funzione, il corpo di un'istruzione o il codice tra `do` e `end`. Una locale con il nome di una variabile esterna la nasconde:

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

In `local name = name .. "!"`, il lato destro si riferisce ancora al `name` esterno.

## Assegnamento multiplo

Lua valuta tutte le espressioni a destra prima di assegnare, quindi uno scambio non richiede una variabile temporanea. I valori mancanti sono `nil`, e i valori in più vengono scartati:

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
local first, second, third = 1, 2
third --> nil
```

L'ordine degli assegnamenti non è definito. Non scrivere `i, t[i] = i + 1, 20`.

## Aritmetica

Gli operatori sono `+`, `-`, `*`, `/`, `%`, `^` e `-` unario. Lavorano tutti sui double, e `/` non arrotonda mai. Il resto `a % b` è `a - math.floor(a / b) * b`, quindi ha il segno di `b`:

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
```

## Confronto

`==` e `~=` non convertono mai i tipi: valori di tipi diversi sono sempre diversi. Tabelle, funzioni e coroutine sono uguali solo quando sono lo stesso valore in memoria. Gli operatori d'ordine lavorano su due numeri o su due stringhe, e sollevano un errore per qualsiasi altra coppia:

```lua
1 == 1.0 --> true
{} == {} --> false
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Logica: and, or, not

`and` e `or` si fermano appena il risultato è noto, e restituiscono uno dei due operandi. `a and b` restituisce `a` se `a` è falso, altrimenti `b`. `a or b` restituisce `a` se `a` è vero, altrimenti `b`. `not` restituisce sempre un booleano:

```lua
nil and 1 --> nil
false or "default" --> "default"
not 0 --> false
```

La costruzione `x = x or default` imposta un valore predefinito quando `x` è `nil` o `false`. L'operatore ternario `cond and a or b` funziona solo quando `a` è vero; se `a` è `nil` o `false`, ottieni `b`:

```lua
local options
(options or {}).port --> nil
(true and "loud" or "quiet") --> "loud"
(true and false or "quiet") --> "quiet"
```

## Lunghezza e concatenazione

`#` è la lunghezza di una stringa in byte o di un array. `..` converte i numeri; scrivi uno spazio dopo un numero, perché `5..` è un numero malformato:

```lua
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

## Precedenza

Dal più basso al più alto:

| Operatori | Associatività |
|---|---|
| `or` | sinistra |
| `and` | sinistra |
| `<` `>` `<=` `>=` `~=` `==` | sinistra |
| `..` | destra |
| `+` `-` | sinistra |
| `*` `/` `%` | sinistra |
| `not` `#` `-` (unario) | sinistra |
| `^` | destra |

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
not 1 == 2 --> false
```

L'ultima riga è `(not 1) == 2`. Quando hai dei dubbi, usa le parentesi.

Avanti: [Tabelle](tables.md).

---
title: Valori e tipi
order: 10
---

# Valori e tipi

Alla fine di questa pagina conosci i tipi di Lua 5.1, che cosa conta come vero, come si comportano i numeri e come funzionano le stringhe.

## Gli otto tipi

`type` restituisce il nome del tipo di un valore. Una variabile non ha un tipo: ne ha uno il suo valore.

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

Un `thread` è una coroutine, e `userdata` è un valore creato dal codice C, come un file aperto.

## Nil e booleani

`nil` è il valore di qualcosa che non c'è: una variabile non impostata, un campo mancante o un argomento mancante. Solo `nil` e `false` sono falsi. Ogni altro valore è vero, anche `0` e la stringa vuota:

```lua
local config = {port = 8080}
config.host --> nil
(0 and "zero is true") --> "zero is true"
(("") and "empty is true") --> "empty is true"
```

## Numeri

Lua 5.1 ha un solo tipo di numero: un numero in virgola mobile a 64 bit. Non ci sono interi. I numeri interi sono esatti fino a 2^53. Scrivi i numeri in decimale, con un esponente, o in esadecimale:

```lua
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
1e3 --> 1000
0xff --> 255
```

Dividere per zero non solleva un errore. Dà infinito, oppure `NaN` ("not a number") per `0/0`. `NaN` è l'unico valore che non è uguale a se stesso:

```lua
1 / 0 --> math.huge
0 / 0 ~= 0 / 0 --> true
```

## Stringhe

Una stringa è una sequenza immutabile di byte. Nessuna operazione modifica una stringa: ognuna restituisce una stringa diversa. `#` conta i byte, non i caratteri:

```lua
#"Lua" --> 3
#"héllo" --> 6
```

La lettera `é` occupa due byte in UTF-8. Usa [`@std.utf8`](../std/text.md) per contare i caratteri.

Scrivi una stringa con apici singoli o doppi. Le sequenze di escape iniziano con una barra rovesciata. `\65` è un valore di byte in decimale; Lua 5.1 non ha `\x41` né `\u{...}`:

```lua
"tab:\tend" --> "tab:\tend"
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
```

Una stringa tra parentesi lunghe non ha escape e può occupare più righe. Lua elimina un a capo subito dopo la parentesi di apertura. Aggiungi segni `=` quando il testo contiene `]]`:

```lua
[[C:\temp]] --> "C:\\temp"
[==[a]]b]==] --> "a]]b"
local poem = [[
first
second]]
poem --> "first\nsecond"
```

## Unire e convertire

`..` unisce le stringhe. Lua converte una stringa in numero nelle operazioni aritmetiche, e un numero in stringa con `..`. I confronti non convertono mai:

```lua
"Lua " .. 5.1 --> "Lua 5.1"
"10" + 5 --> 15
10 .. 20 --> "1020"
"10" == 10 --> false
```

`tostring` e `tonumber` convertono di proposito. `tonumber` restituisce `nil` quando il testo non è un numero. Il secondo argomento è la base, da 2 a 36:

```lua
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tostring(12.5) --> "12.5"
```

## Come stampano i numeri

`tostring` usa 14 cifre significative e scrive i numeri interi senza il punto decimale:

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1e15) --> "1e+15"
```

Avanti: [Variabili, ambito e operatori](variables.md).

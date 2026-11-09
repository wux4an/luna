---
title: Eseguire altri programmi
order: 190
---

# Eseguire altri programmi

[`@std.process`] esegue altri programmi e legge ciò che stampano, oppure li avvia e comunica con loro mentre girano. Passa il programma e i suoi argomenti come lista. Gli esempi qui sotto eseguono `luna` stesso, che è sempre disponibile, quindi possono girare nei test. Gli altri programmi seguono lo stesso schema.

## Eseguire un programma e leggere il suo output

[`process.run`] esegue un programma fino alla fine e restituisce il risultato. Il risultato ha lo stato di uscita in `code`, l'output in `stdout` e `stderr`, e il flag `ok`, che vale `true` per lo stato `0`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "version" }))
result.ok --> true
result.stdout:match("^luna ") --> "luna "
```

Un programma che termina con un altro stato non è un errore per [`process.run`]. Controlla `ok` o `code`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "no-such-command" }))
result.ok --> false
result.code --> 2
```

[`process.output`] è la forma breve per un programma che deve riuscire. Restituisce l'output, oppure `nil` con un messaggio e un codice quando il programma fallisce.

## Impostare la directory e un limite di tempo

Passa `cwd` per eseguire il programma in un'altra directory. Passa `timeout` in secondi: quando il tempo scade, il programma viene fermato. Il risultato ha allora `timed_out` impostato:

```lua no-run
local process = require("@std.process")

local result = assert(process.run({ "make", "-j4" }, { cwd = "build", timeout = 600 }))
if result.timed_out then
  print("the build took longer than 10 minutes")
end
```

## Comunicare con un programma in esecuzione

[`process.spawn`] avvia il programma e restituisce subito il controllo. Con `stdin = "pipe"` e `stdout = "pipe"`, l'input e l'output del programma sono pipe che il programma può leggere e scrivere mentre gira. Attendi il programma con `child:wait`:

```lua no-run
local process = require("@std.process")

local child = assert(process.spawn({ "sort" }, { stdin = "pipe", stdout = "pipe" }))
child:write("pear\napple\n")
child:close_stdin()
for line in child:lines() do print(line) end
child:wait()
```

## Cosa può andare storto

- `not_found`: il programma non è in `PATH`. Dai il suo percorso completo, oppure controlla l'ortografia.
- `permission`: il file non è eseguibile. Controlla i suoi permessi con [`fs.stat`].
- Un programma che attende un input non termina. Dai un valore a `stdin`, oppure chiudilo, oppure imposta un `timeout`.

```lua
local process = require("@std.process")

local result, message, code = process.run({ "no-such-program-xyz" })
result --> nil
code --> "not_found"
```

## Vedi anche

- [Eseguire più cose insieme](tasks.md): attendere più programmi contemporaneamente.
- [Leggere, scrivere e osservare file](files.md): i file che un programma legge e scrive.

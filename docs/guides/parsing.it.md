---
title: Analizzare il testo
order: 200
---

# Analizzare il testo

Luna ha quattro strumenti per trovare corrispondenze nel testo, e ognuno è adatto a un lavoro diverso. Le funzioni di stringa di Lua trovano pattern semplici. [`@std.pattern`] trova corrispondenze con i glob dei nomi di file. [`@std.regex`] esegue espressioni regolari con PCRE2. [`@std.peg`] costruisce parser a partire da regole. Per i dati in un formato noto, [`@std.csv`] e [`@std.markdown`] analizzano interi documenti. Questa guida mostra ciascuno con un breve esempio.

## Trovare pattern semplici con le funzioni di stringa

`string.match` e `string.gsub` di Lua leggono un pattern semplice. Un pattern Lua non è un'espressione regolare: non ha alternative, e `%` fa da escape per i suoi caratteri speciali:

```lua
local key, value = ("timeout=30"):match("(%w+)=(%w+)")
key --> "timeout"
value --> "30"
```

Usa le funzioni di Lua per forme brevi e fisse, come una chiave e un valore. Usa [`@std.regex`] per alternative, parti opzionali e classi Unicode.

## Trovare nomi di file con i glob

[`pattern.match`] dice se un percorso corrisponde a un glob. `*` corrisponde a qualsiasi carattere in un solo nome, `**` corrisponde a qualsiasi numero di directory, e `{a,b}` corrisponde a una delle due alternative:

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.lua", "src/lib/json.lua") --> true
pattern.match("*.{md,txt}", "notes.txt") --> true
pattern.match("*.lua", "docs/index.md") --> false
```

[`pattern.filter`] mantiene i nomi di una lista che corrispondono. Le stesse regole dei glob valgono per [`fs.glob`] e per [`@std.embed`].

## Trovare testo con un'espressione regolare

[`regex.test`] dice se un pattern corrisponde. [`regex.match`] restituisce la prima corrispondenza. L'indice `0` contiene la corrispondenza intera, i gruppi partono da `1`, e un gruppo con nome è disponibile anche con il suo nome:

```lua
local regex = require("@std.regex")

regex.test("\\d+", "order 66") --> true

local m = regex.match("(?<id>\\d+)-(\\d+)", "pages 10-12")
m[0] --> "10-12"
m.id --> "10"
m[2] --> "12"
```

[`regex.compile`] analizza un pattern una sola volta e restituisce un oggetto con gli stessi metodi. Conserva l'oggetto quando un programma usa il pattern molte volte. [`regex.gsub`] sostituisce le corrispondenze, e la sostituzione può essere una funzione che riceve ogni corrispondenza:

```lua
local regex = require("@std.regex")

local digits = regex.compile("\\d+")
local result, count = digits:gsub("a1 b22 c333", function(m)
  return tostring(#m[0])
end)
result --> "a1 b2 c3"
count --> 3
```

## Costruire un parser a partire da regole

[`@std.peg`] è LPeg, una libreria di espressioni di parsing. Una regola è un valore, e le regole si combinano con `*` (in sequenza), `+` (come scelta) e `^` (come ripetizione). `peg.C` cattura il testo che una regola corrisponde:

```lua
local peg = require("@std.peg")

local digits = peg.R("09") ^ 1
local pair = peg.C(digits) * "=" * peg.C(digits)

local key, value = pair:match("12=34")
key --> "12"
value --> "34"
```

## Leggere CSV

[`csv.decode`] restituisce le righe di un testo CSV come array. Con `header = true`, la prima riga dà il nome ai campi, e ogni riga è una tabella con quei nomi:

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode("name,city\nAna,Madrid\nBo,\"Porto, PT\"\n", { header = true }))
rows[1].name --> "Ana"
rows[2].city --> "Porto, PT"
```

[`csv.encode`] fa l'operazione inversa. Mette tra virgolette un campo che contiene una virgola, un apice o un a capo.

## Leggere Markdown

[`markdown.to_html`] converte Markdown in HTML. [`markdown.parse`] restituisce un albero sintattico, che puoi modificare prima di produrre l'output:

```lua
local markdown = require("@std.markdown")

markdown.to_html("# Title\n\nSome *text*.\n") --> "<h1>Title</h1>\n<p>Some <em>text</em>.</p>\n"
```

## Cosa può andare storto

- Un pattern Lua che ti aspetti funzioni come un'espressione regolare trova meno di quanto vuoi. Passa a [`@std.regex`].
- [`regex.match`] solleva un errore per un pattern non valido quando chiami la funzione del modulo. Compila il pattern con [`regex.compile`] per verificarlo prima, e leggi il messaggio.
- Un campo tra virgolette non chiuso dà `nil`, un messaggio e il codice `invalid`. Un apice dentro un campo tra virgolette si scrive due volte, come in `"say ""hi"""`.

## Vedi anche

- [Leggere i file di configurazione](settings.md): i formati strutturati che luna legge.
- [Generare testo e HTML](templates.md): la direzione opposta, dai dati al testo.

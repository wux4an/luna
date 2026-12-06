---
title: Esegui codice prima della compilazione
order: 120
---

# Esegui codice prima della compilazione

Un progetto può avere un `build.lua` nella radice. `luna build` lo esegue prima di compilare il programma, come Cargo esegue `build.rs`. Lo script genera moduli e file Lua, compila C con il compilatore di luna, scarica sorgenti, esegue strumenti e dice cosa linkare. Poi la compilazione prosegue con ciò che lo script ha prodotto.

Lo script usa [`@std.build`], che esiste solo in `build.lua`. Gli esempi qui sotto sono mostrati come si scrivono in quel file, quindi i loro blocchi non girano nei test.

## Quando gira lo script

`luna build`, `luna run` e `luna test` eseguono prima `build.lua`, in modalità progetto. `luna run app.lua` e `luna build app.lua` non lo eseguono mai, e `luna lint`, `luna doc` e `luna lsp` leggono ciò che ha generato l'ultima esecuzione.

`luna build` esegue lo script una volta per ogni target. `luna run` e `luna test` lo eseguono per questa macchina, in modalità `debug`.

Lo script gira di nuovo solo quando è cambiato qualcosa che ha letto: un file letto, i file che una sorgente C include, una variabile d'ambiente, un permesso dato o negato, `build.lua` stesso, luna, il target, la modalità, `SOURCE_DATE_EPOCH` o `[build]`. Altrimenti luna riusa i risultati. Un file che legge solo uno strumento, come uno schema, richiede `build.input("schema.sql")`.

Per usare un altro file, o nessuno, imposta `script` in `Luna.toml`:

```toml
[build]
script = "tools/build.lua"
```

`script = false` non esegue nessuno script.

## Genera un modulo e un file

`build.module` aggiunge un modulo Lua al programma. `build.file` aggiunge un file che [`embed.file`] legge come `@build/<percorso>`:

```lua ignore
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

Il programma chiama `require("version")` e `embed.file("@build/banner.txt")`. Funzionano allo stesso modo in `luna run`, `luna test` e in un binario compilato. Il modulo non può avere il nome di un modulo delle tue sorgenti: è l'errore `E1104`.

`build.target` è ciò per cui è fatto il programma, e `build.host` è la macchina che esegue la compilazione. Per dare forma al programma, usa `build.target`.

## Compila C in un modulo nativo

`build.cc` compila C e C++ con il compilatore di luna, per il target o, con `host = true`, per questa macchina. `build.native` linka gli oggetti nel programma come un modulo:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)
```

Il file C esporta `luaopen_fast`, e il programma chiama `require("fast")`. Un programma che non richiede il modulo non lo contiene. Gli oggetti sono messi in cache in base a ciò che legge il compilatore, quindi una seconda esecuzione non compila nulla.

Il compilatore segue le regole dello script. Scrive solo nella cache di luna, e un file che legge (un'intestazione, un file di `#embed`, una sorgente) fuori dal progetto richiede `read:<percorso>` (`E1102`). `flags` accetta solo flag che non possono nominare un file: avvisi (`-W<nome>`), ottimizzazione (`-O`), flag di generazione del codice di `-f` (`-fPIC`, `-fvisibility=hidden`, `-fno-strict-aliasing`…), `-m`, `-g`, `-D`, `-U` e `-std`. Ogni altro flag (`-o`, `-MF`, `-include`, `-I`, `@file`, `-fproc-stat-report=…`) è rifiutato (`E1103`): usa `includes`, `defines` e `std`. Una sorgente può chiedere con `__has_include` se un file fuori dal progetto esiste; non scopre altro. Una sorgente è C o C++ (`.c`, `.cc`, `.cpp`, `.cxx`): i file assembly, e l'assembly inline con `.incbin`, `.include`, `.macro` o `.rept` (l'assembler legge file che l'elenco delle dipendenze non mostra), sono rifiutati (`E1103`).

luna è un binario statico e non carica oggetti condivisi, quindi un modulo nativo viene linkato in un programma. `luna build` lo linka. `luna run` compila il progetto per questa macchina in modalità `debug` ed esegue quel programma. `luna test` fa lo stesso per ogni file di test che richiede un modulo nativo (direttamente o tramite un modulo di `src/`): compila quel file in un programma per questa macchina in modalità `debug` e lo esegue con lo stesso rapporto, filtro, timeout e snapshot. I file che non ne richiedono nessuno girano dentro luna come sempre. Solo i benchmark (`--bench`) e i doctest non possono caricare un modulo nativo (`E1108`). I `require` di un file di test vengono cercati quando il programma è costruito, come li cerca `luna build`: un nome scritto come stringa. Un `package.path` che il file cambia, o un nome che calcola, non viene seguito. Questi programmi vengono collegati uno alla volta, anche con `-j`.

## Esegui strumenti e scarica sorgenti

`build.run` esegue luna stesso, un programma che lo script ha compilato, o un programma dell'host. Ognuno richiede il permesso `run`, più sotto. Non usa shell. `build.executable` linka uno strumento, e `inputs` nomina i file che legge solo lo strumento:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "tools/gen.c" }, host = true })
local gen = build.executable({ name = "gen", objects = objects, host = true })
local result = assert(build.run(gen, { "--table" }, { inputs = { "data.csv" } }))
build.module("table", "return " .. ("%q"):format(result.stdout))
```

`build.fetch` scarica un file una volta. Dai lo SHA-256 del file, e luna lo controlla prima che qualcosa usi i byte. Un file con un altro hash ferma la compilazione (`E1109`). Il file è conservato per hash, quindi una seconda compilazione non lo scarica di nuovo. Uno script legge solo ciò che ha scaricato, non ciò che hanno scaricato altri progetti:

```lua ignore
local build = require("@std.build")

local dir = assert(build.fetch({
  url = "https://example.org/lib-1.2.tar.gz",
  sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  extract = { strip = 1 },
}))
build.native("lib", build.cc({ sources = { "c/glue.c" }, includes = { "c" } }))
```

## Dai i permessi

Lo script gira in un sandbox. Il suo codice legge i file del progetto e quelli dell'installazione di luna che un compilatore legge (le sue intestazioni e quelle del runtime), e scrive solo in `build.out`; luna scrive ciò che lo script chiede (`build.module`, `build.file`, `build.install`) e la copia dell'editor, mai attraverso un link. Tutto il resto è un permesso, come in Deno:

| Permesso | Consente | Flag |
|---|---|---|
| `net` | `build.fetch` di un URL `http` o `https` | `--allow-net` |
| `run:<nome>` | `build.run` di luna (`run:luna`), di un programma che lo script ha compilato (`run:<suo nome>`) o di un programma dell'host | `--allow-run=<nome>` |
| `env:<NOME>` | `build.env("NOME")` | `--allow-env=<NOME>` |
| `read:<percorso>` | leggere sotto quella directory | `--allow-read=<percorso>` |

I flag `--allow-run`, `--allow-env` e `--allow-read` prendono una lista separata da virgole, e consentono tutto il loro tipo quando non hanno valore. `-A` consente tutto. Metti in `Luna.toml` i permessi di cui un progetto ha sempre bisogno:

```toml
[build]
allow = ["net", "run:docker"]
```

Quando lo script ha bisogno di un permesso che non hai dato e luna gira su un terminale, luna chiede. `y` consente quell'accesso per questo comando, `n` lo rifiuta, e `A` consente tutti gli accessi di quel tipo per questo comando. Nulla viene ricordato. Senza terminale, o con `--no-prompt`, l'accesso è rifiutato, e il messaggio nomina il flag e la voce di `allow` che lo concedono (`E1102`).

Il sandbox confina lo script Lua stesso: legge i file del progetto e quelli dell'installazione di luna che un compilatore legge (le sue intestazioni e quelle del runtime), e scrivere fuori da `build.out` è rifiutato (`E1103`). Un programma che consenti di eseguire, luna e i programmi che lo script ha compilato inclusi, gira con i tuoi diritti, fuori dal sandbox: con `run:luna` lo script può eseguire qualsiasi comando di luna, come `luna cc -o /ovunque`. Compilare con `build.cc` non richiede permessi, e il compilatore segue le regole dello script.

`allow` nel `Luna.toml` di un progetto che cloni dà quei permessi senza chiedere. Leggi `[build]` e `build.lua` prima di eseguire un progetto che non è tuo.

## Compila senza programma Lua

Un progetto può essere solo il suo script di compilazione. Imposta `entry = false`, e `luna build` esegue lo script e installa ciò che ha prodotto in `dist/`, o nella directory di `-o`:

```toml
[build]
entry = false
```

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/tool.c" } })
local tool = build.executable({ name = "tool", objects = objects })
build.install(tool, "bin/tool")
```

`luna run` non ha un programma da eseguire in un progetto così (`E1110`). `build.install` e il binario stesso non scrivono attraverso un link: un `dist` che è un link, o una directory della destinazione che lo è, viene rifiutato (`E1112`).

## Di' cosa hai fatto

`build.summary` dice a luna cosa ha fatto lo script. luna lo scrive come ultima riga della compilazione, nel suo stile e nella sua lingua:

```lua ignore
build.summary({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" })
```

```text
● built site: 12 pages in dist
  dist/index.html
```

`made` è obbligatorio. `count` (un numero intero), `unit`, `into` e `link` sono testo facoltativo. `message` sostituisce la frase di luna, e i campi riempiono le sue `{graffe}`:

```lua ignore
local color = require("@std.color")

build.summary({
  made = "site", count = 12, unit = "pages", into = "dist",
  message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
})
```

I colori arrivano a un terminale e vengono tolti in una pipe o con `NO_COLOR`. Lo script non può chiedere al terminale la sua profondità, quindi dai un valore a `color.paint`. Ogni altro carattere di controllo viene tolto. `build.summary` sono dati e non richiede permessi. Chiamalo una volta: una seconda chiamata, un campo che non esiste o un tipo sbagliato è un errore. Senza, una compilazione senza programma Lua dice quanti file ha installato.

## Usa i moduli generati nell'editor

L'ultima esecuzione copia anche i moduli e i file in `.luna/build/` nel progetto. `luna lint`, `luna doc` e `luna lsp` li leggono lì, quindi `require("version")` ha i suoi tipi senza eseguire lo script. `luna init` aggiunge `.luna/` a `.gitignore`. L'editor offre `@std.build` solo nello script di compilazione. Con più target, tiene i moduli dell'ultimo. Non viene scritta attraverso un link: se `.luna` è un link, luna lo segnala (`W1102`) e lo lascia com'è.

## Mantieni la compilazione riproducibile

Le stesse sorgenti danno lo stesso binario, da qualsiasi directory. I moduli generati si chiamano `@build/<nome>.lua`, e gli oggetti sono compilati con i prefix map di luna. Lo script non può leggere l'orologio né i numeri casuali: `os.time()` è `SOURCE_DATE_EPOCH`, o 0, e i numeri casuali sono fissi. Le sorgenti C vedono lo stesso: `__DATE__`, `__TIME__` e `__TIMESTAMP__` sono quella data. `tostring` di una tabella o di una funzione mostra un numero, non un indirizzo; l'ordine di `pairs` su chiavi che non sono stringhe non è fisso, quindi non lasciare che decida ciò che lo script genera. `SOURCE_DATE_EPOCH` è un numero intero di secondi in cifre; qualsiasi altra cosa è `E1113`.

## Cosa può andare storto

- Lo script si è fermato con un errore: il messaggio ha la riga di `build.lua` (`E1101`).
- Un passo C è fallito: prima vengono i messaggi del compilatore (`E1106`).
- `@std.build` è stato richiesto fuori dallo script di compilazione (`E1111`).

## Vedi anche

- [Compilare C con luna cc](native.md): usa il compilatore a mano.
- [Includi file nel binario](embed.md): leggi i file che lo script genera.
- [Configura un progetto](config.md): la tabella `[build]`.

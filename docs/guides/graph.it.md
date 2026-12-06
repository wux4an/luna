---
title: Vedere come si incastrano i moduli
order: 25
---

# Vedere come si incastrano i moduli

`luna graph` mostra come un programma è fatto di moduli: quale modulo dipende da quale, cosa viene da `@std` e dalle tue librerie, dove sono i cicli e cosa aggiunge ogni pezzo a un binario. Legge gli stessi `require` letterali che `luna build` trova nel bytecode, quindi non esegue mai il tuo programma.

## Leggere l'albero

Senza argomenti, `luna graph` disegna l'ingresso del progetto e ciò che richiede. Va bene anche un file: `luna graph app.lua`.

```text
src/main.lua
├── greet
│   ├── util
│   └── @std.tablex
├── util ↑
├── @std.tablex ↑
└── @std.int64 ◆
```

Ogni modulo sta sotto il primo modulo che lo ha richiesto, nell'ordine dei `require`. `↑` segna un modulo già mostrato sopra, `↺` un require che chiude un ciclo (i cicli sono elencati con il percorso completo alla fine) e `◆` un modulo con codice nativo. I moduli di una libreria mostrano il pacchetto tra parentesi quadre. Aggiungi `--std` per espandere `@std`: i suoi moduli, le parti interne e i nuclei nativi. `--depth 2` mantiene ciò che è al massimo a due `require` dall'ingresso, contati sul percorso più breve (ciò che l'ingresso richiede direttamente resta sempre a 1); un modulo che ha perso ciò che richiede finisce con `…`. I segni attenuati dicono `generato` per un modulo fatto da `build.lua` e `non scaricato` per una dipendenza i cui file non sono su disco. L'albero sta nella larghezza del terminale: un nome lungo è tagliato con `…` e una catena profonda ripiega il rientro in `…(+N)`.

## Scegliere un formato

`--format` sceglie come è scritto il grafo:

| Formato | Cosa ottieni |
|---|---|
| `tree` | l'albero qui sopra, il predefinito |
| `grouped` | i moduli del progetto, poi i pacchetti e `@std` in blocchi, con chi li usa |
| `dot` | DOT di Graphviz, per altri strumenti |
| `json` | lo stesso grafo con `version`, `nodes`, `edges` (con la riga di ogni `require`) e `cycles`, per programmi e agenti |
| `svg` | un'immagine che luna disegna, con `--layout down\|right\|radial` e `--style box\|dot` |
| `treemap` | un SVG i cui rettangoli sono ciò che ogni modulo aggiunge a un binario |

Un'immagine richiede `-o file` o una pipe: `luna graph --format svg -o modules.svg`. L'SVG non ha script, segue il tema chiaro e scuro, e ogni modulo è un gruppo con un titolo che mostra nome, pacchetto e percorso al passaggio del mouse e, con `--sizes`, la dimensione e cosa farebbe risparmiare rimuoverlo.

## Trovare chi usa un modulo

`--focus` tiene ciò da cui un modulo dipende e ciò che lo usa:

```text
used by
├── greet
│   └── src/main.lua
└── src/main.lua ↑

util
depends on
  nothing
```

## Vedere quanto pesa ogni modulo

`--sizes` aggiunge due colonne: cosa ogni modulo aggiunge a un binario e cosa farebbe risparmiare rimuoverlo, contando solo ciò che nient'altro richiede. I moduli Lua pesano il loro bytecode e i moduli nativi di `@std` il loro oggetto compilato per il target. Sceglili con `-t` e `-O` come in `luna build`; hanno senso solo con `--sizes` (o `--format treemap`) e senza sono un errore d'uso.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B       471 B
│   ├── util                                                                    220 B       220 B
│   └── @std.tablex                                                           27.5 KB     27.5 KB
└── @std.int64 ◆                                                              41.3 KB     41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## Vedere i pacchetti

`luna graph --deps` mostra i pacchetti di `Luna.lock`, ciascuno con la versione fissata e i moduli che fornisce, sotto i pacchetti che lo richiedono. Un pacchetto già mostrato è segnato `↑`, uno che torna a un pacchetto sopra `↺` e uno che il lock non ha `(non è in Luna.lock)`. Un progetto che dichiara `[dependencies]` ma non ha `Luna.lock` riceve un errore che rimanda a `luna tidy`.

## Cosa conviene sapere

- `luna graph` non scarica mai nulla. Legge `Luna.lock` e ciò che c'è in `.luna/deps`: una dipendenza i cui file non ci sono è un nodo segnato `non scaricato` (`luna tidy` li scarica). Non scrive nulla in `.luna/`; esegue solo il `build.lua` del progetto, come `luna build`.
- Ogni `require` letterale è un arco, anche quello dentro una funzione, quindi un `require` pigro (quello che evita un ciclo al caricamento, come quello fra `@std.tty` e `@std.color`) compare come ciclo.
- Un modulo che non si trova, o un file che non compila, ferma il grafo con l'errore che darebbe `luna build`.
- `-o` non sovrascrive mai un modulo del programma.

## Nel sito di documentazione

`luna doc` aggiunge una pagina «Grafo dei moduli» al sito di un progetto con ingresso: l'SVG e l'albero come testo, ogni nome collegato alla pagina del suo modulo.

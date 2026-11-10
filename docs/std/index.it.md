---
title: La libreria standard
order: 60
---

# La libreria standard

La libreria standard, `@std`, ha 60 moduli. Ognuno si carica con `require("@std.<name>")`, e anche `std.<name>` funziona. I moduli sono raggruppati per argomento nelle pagine di questa sezione. Ogni modulo è documentato con ogni funzione, e ogni esempio della sua documentazione è testato.

| Modulo | A cosa serve |
|---|---|
| [`@std.archive`] | Legge, scrive ed estrae archivi `tar` e `zip`, senza lasciare che un archivio ostile esca dalla sua directory. |
| [`@std.async`] | Task, gruppi, canali, timeout e cancellazione, su un solo event loop. |
| [`@std.bench`] | Benchmark che riportano il tempo e la frequenza di ogni funzione. |
| [`@std.bit`] | Operazioni sui bit degli interi. |
| [`@std.bytes`] | Dati binari nelle stringhe: costruire, leggere e dividere byte. |
| [`@std.cc`] | Esegue i compilatori C e C++ di luna da uno script sotto `luna run`. |
| [`@std.class`] | Classi con ereditarietà, e controlli della classe di un oggetto. |
| [`@std.cli`] | Programmi a riga di comando con flag, comandi, aiuto e richieste. |
| [`@std.collections`] | Mappe ordinate, insiemi, code, heap, contatori e una cache LRU. |
| [`@std.color`] | Colori e stili per l'output del terminale, con palette e gradienti. |
| [`@std.compress`] | Compressione gzip, zlib, deflate, brotli e zstd. |
| [`@std.crypto`] | Digest, chiavi, firme, cifratura e derivazione di chiavi. |
| [`@std.csv`] | Righe e record CSV, con intestazioni. |
| [`@std.datetime`] | Date, orari e fusi orari dal database IANA. |
| [`@std.dotenv`] | File `.env` con righe `NOME=valore`. |
| [`@std.embed`] | File che `luna build` mette dentro un binario. |
| [`@std.encoding`] | Base64, base32, base58, esadecimale, percent e altre codifiche di byte. |
| [`@std.env`] | Variabili d'ambiente, la directory corrente e le directory abituali di un utente. |
| [`@std.fmt`] | Formatta numeri, dimensioni, tabelle e forme plurali per le persone. |
| [`@std.fs`] | Legge, scrive, elenca e osserva file e directory. |
| [`@std.hash`] | Hash veloci come CRC-32, xxHash e FNV, per tabelle e checksum. |
| [`@std.html`] | Analizza HTML come fa un browser, ed effettua l'escape del testo per esso. |
| [`@std.http`] | Codici di stato HTTP, errori e intestazioni. |
| [`@std.i18n`] | Messaggi tradotti, con le forme plurali di ogni lingua. |
| [`@std.ini`] | File INI, con le loro sezioni e chiavi. |
| [`@std.int64`] | Interi a 64 bit, che un numero Lua non può contenere esattamente. |
| [`@std.iter`] | Iteratori su intervalli, stringhe, tabelle e array. |
| [`@std.json`] | JSON, con JSON Lines e interi esatti. |
| [`@std.log`] | Log con livelli e campi, come testo o JSON. |
| [`@std.markdown`] | Markdown come albero di sintassi o come HTML, con front matter. |
| [`@std.math`] | Matematica oltre la libreria math di Lua: limiti, interpolazione e funzioni intere. |
| [`@std.mime`] | Il tipo MIME di un nome di file, e le estensioni di un tipo. |
| [`@std.net`] | Socket TCP e Unix, UDP, DNS e indirizzi IP. |
| [`@std.password`] | Hash delle password con Argon2id, e verifica degli hash bcrypt. |
| [`@std.path`] | Unisce, divide e pulisce i percorsi come testo, senza toccare il disco. |
| [`@std.pattern`] | Glob sui nomi di file come `*.lua` e `**`. |
| [`@std.peg`] | Parser costruiti da regole, con LPeg. |
| [`@std.process`] | Esegue altri programmi, legge il loro output e comunica con essi mentre girano. |
| [`@std.random`] | Numeri casuali: un generatore con seme per i test, e uno sicuro per i segreti. |
| [`@std.regex`] | Espressioni regolari con PCRE2 e il suo JIT. |
| [`@std.schema`] | Verifica che un valore abbia la forma che una descrizione indica. |
| [`@std.semver`] | Versioni semantiche: analizzarle, confrontarle e trovare intervalli. |
| [`@std.serialize`] | Valori Lua come sorgente Lua, e viceversa, in un ordine deterministico. |
| [`@std.shlex`] | Divide e unisce le righe di comando come le legge una shell. |
| [`@std.signal`] | Handler dei segnali che il sistema invia a un programma, come Ctrl-C. |
| [`@std.sql`] | Tabelle dichiarate in Lua, query, relazioni, transazioni e migrazioni. |
| [`@std.sqlite`] | Un database SQLite, con impostazioni di default sicure. |
| [`@std.tablex`] | Funzioni di supporto per le tabelle: copia, unione, filtro, ricerca e confronto. |
| [`@std.template`] | Template di testo e HTML, con output con escape. |
| [`@std.test`] | Test con gruppi, casi a tabella, snapshot, spie e tempo finto. |
| [`@std.text`] | Taglia, divide, riempie, va a capo e cambia le maiuscole del testo. |
| [`@std.time`] | L'ora attuale, l'orologio monotono, le durate e la pausa. |
| [`@std.tls`] | Connessioni e server TLS, con certificati. |
| [`@std.toml`] | Documenti TOML, come quelli di configurazione. |
| [`@std.tty`] | Terminali: colori, cursore, dimensione dello schermo e tasti. |
| [`@std.url`] | URL analizzati come li analizza lo standard WHATWG, e stringhe di query. |
| [`@std.utf8`] | Testo UTF-8: caratteri, lunghezze, maiuscole, normalizzazione e larghezza. |
| [`@std.uuid`] | UUID, ULID e identificatori ordinati nel tempo. |
| [`@std.xml`] | Documenti XML: analizzare, scrivere e trovare elementi. |
| [`@std.yaml`] | Documenti YAML, con lo schema core di YAML 1.2. |

## Quale modulo mi serve?

- Per leggere o scrivere un file di configurazione: [`@std.toml`], [`@std.yaml`], [`@std.json`], [`@std.ini`] o [`@std.dotenv`]. Vedi [Leggi i file di configurazione](../guides/settings.md).
- Per lavorare con file e directory: [`@std.fs`] e [`@std.path`].
- Per eseguire un altro programma: [`@std.process`].
- Per creare un programma a riga di comando: [`@std.cli`].
- Per servire o chiamare HTTP: [`@std.http.server`] e [`@std.http.client`].
- Per salvare dati in un database: [`@std.sqlite`] o [`@std.sql`].
- Per calcolare l'hash di una password: [`@std.password`]. Per cifrare o firmare dati: [`@std.crypto`].
- Per eseguire lavori nello stesso momento: [`@std.async`].
- Per confrontare testo: [`@std.regex`] per le espressioni regolari, o [`@std.pattern`] per i nomi di file.
- Per lavorare con date e fusi orari: [`@std.datetime`].
- Per scrivere test: [`@std.test`]. Per misurare la velocità: [`@std.bench`].

## Vedi anche

- [Guide pratiche](../guides/index.md): compiti che usano più moduli insieme.
- [Riferimento](../reference/index.md): i flag, le impostazioni e i codici di luna.

---
title: Luna.toml
order: 20
---

# Luna.toml

`Luna.toml` segna un progetto. Luna lo legge dalla directory più vicina che ne contiene uno, prima la directory corrente e poi ciascuna directory superiore. Il file ha sette tabelle: `[package]`, `[build]`, `[test]`, `[tasks]`, `[lint]`, `[fmt]` e `[doc]`. Ogni tabella e ogni chiave sono facoltative tranne `[package]`, il suo `name` e la sua `version`. Tabelle e chiavi sconosciute sono errori.

Un file completo con i valori di default scritti per esteso:

```toml
[package]
name = "greeter"
version = "0.1.0"
description = "Greets people."

[build]
entry = "src/main.lua"
output = "dist"
optimize = "speed"
targets = ["linux/amd64"]
allow = []

[test]
paths = ["tests", "src"]
timeout = 60
jobs = 0
```

## `[package]`

Il pacchetto è obbligatorio. Il suo nome è il nome del progetto e del binario.

| Chiave | Tipo | Default | Significato |
|---|---|---|---|
| `name` | stringa | obbligatorio | Il nome del pacchetto: `[a-z][a-z0-9_-]*`, al massimo 64 caratteri. |
| `version` | stringa | obbligatorio | `MAJOR.MINOR.PATCH`, come `0.1.0`, con un suffisso `-` o `+` facoltativo. |
| `description` | stringa | nessuna | Una frase sul progetto. |
| `modules` | stringa | `"src"` | Dove sono i moduli di un progetto libreria, per i progetti che ne dipendono. |

## `[build]`

Impostazioni di `luna build` in modalità progetto. I flag di `luna build` le sostituiscono.

| Chiave | Tipo | Default | Significato |
|---|---|---|---|
| `entry` | percorso o `false` | `src/main.lua` | Lo script di ingresso del programma. `false` significa che non c'è un programma: gira solo lo script di compilazione. |
| `output` | percorso | `dist` | La directory dei binari. |
| `optimize` | `speed`, `size` o `debug` | `speed` | Per che cosa viene ottimizzato il binario. Vedi [Target e modalità di ottimizzazione](targets.md). |
| `targets` | array di stringhe | `[]` | I target per cui compilare, come `"linux/arm64"`. Una lista vuota indica questa macchina. |
| `script` | percorso o `false` | `build.lua` | Lo script di compilazione, eseguito prima della compilazione. `false` non ne esegue nessuno. Vedi [Esegui codice prima della compilazione](../guides/build-script.md). |
| `allow` | array di stringhe | `[]` | Permessi che lo script ha senza chiedere: `net`, `run:<nome>`, `env:<NOME>` e `read:<percorso>`. |

Un percorso è relativo al progetto e non può contenere componenti `.` o `..`.

## `[test]`

Impostazioni di `luna test`.

| Chiave | Tipo | Default | Significato |
|---|---|---|---|
| `paths` | array di percorsi | `["tests", "src"]` | Dove `luna test` cerca i file di test. |
| `timeout` | numero intero di secondi | `60` | Il limite di tempo di ogni file di test. `0` significa nessun limite. |
| `jobs` | numero intero | `0` | I file di test che girano nello stesso momento. `0` significa uno per core. |

## `[tasks]`

I lavori del progetto, eseguiti da `luna task`. Ogni task è una tabella con il nome della sua chiave: `[tasks.gen]`. Vedi [Esegui i task di un progetto](../guides/project-tasks.md).

| Chiave | Tipo | Default | Significato |
|---|---|---|---|
| `desc` | stringa | nessuno | Una riga che `luna task` mostra nel suo elenco. |
| `script` | percorso | nessuno | Un file Lua, eseguito come `luna run <file>` dalla radice del progetto. |
| `luna` | array di stringhe | nessuno | Gli argomenti di luna stesso: `["test", "--filter", "fs"]` esegue `luna test --filter fs`. Non può essere vuoto. |
| `depends` | array di nomi | nessuno | I task che girano prima di questo, nell'ordine scritto. |
| `env` | tabella di stringhe | nessuno | Variabili aggiunte all'ambiente del task. |

```toml
[tasks.check]
desc = "Tutto ciò che si esegue prima di un commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

- Un nome rispetta `[a-z0-9][a-z0-9_:-]*` e ha al massimo 64 caratteri.
- Un task ha al massimo una tra le chiavi `script` e `luna`. Un task senza nessuna è un gruppo e ha bisogno di `depends`.
- Ogni nome in `depends` è un task, e nessuna catena di `depends` torna al proprio task.
- Il percorso di `script` è relativo al progetto e segue le regole dei percorsi qui sopra. Il file può mancare quando `Luna.toml` viene caricato: `luna task` lo controlla quando il task sta per girare.
- Luna controlla `[tasks]` ogni volta che carica `Luna.toml`, per ogni comando.

## `[dependencies]`

Le librerie che il progetto usa (vedi [Usare le librerie di altri](../guides/dependencies.md)). Una chiave è il nome di una dipendenza: `<host>/<percorso>`, il percorso di un repository git. Un valore è una stringa di requisito, o una tabella con esattamente una tra `version` e `commit`. luna add scrive questa tabella, ordinata, e mantiene i commenti sulle sue righe; il resto del file resta com'è. `Luna.lock` fissa i file esatti.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Un requisito git `v1.2.0` significa `>= 1.2.0, < 2.0.0` (`0.x`: sotto la minor successiva). Un nome errato è `E1201`, un valore errato `E0603`.

## `[lint]`

Impostazioni di `luna lint`, e dei controlli che `luna build`, `luna run` e `luna test` fanno con esso.

| Chiave | Tipo | Default | Significato |
|---|---|---|---|
| `enabled` | booleano | `true` | `false` disattiva i controlli che `luna build`, `luna run` e `luna test` fanno. `luna lint` continua a funzionare. |
| `exclude` | array di stringhe | `[]` | Pattern glob dei file che il linter salta. |
| `globals` | array di stringhe | `[]` | Nomi globali definiti, per esempio `"love"`. |
| `levels` | tabella | `{}` | Il livello di ogni lint, per codice, per nome o per gruppo. Vedi sotto. |

I livelli sono `"allow"`, `"warn"` o `"deny"`. Un gruppo è uno tra `correctness`, `suspicious`, `style`, `complexity`, `perf`, `pedantic`, `annotations` e `doc`. Un codice o un nome indica un solo lint, per esempio `L3005` o `redundant-return`:

```toml
[lint.levels]
pedantic = "warn"
L3005 = "allow"
```

La riga di comando cambia questi livelli per una sola esecuzione: `-W`, `-A` e `-D` in [Controllare il codice con il linter](../guides/lint.md).

## `[fmt]`

Impostazioni di `luna fmt`. Ogni chiave è un'opzione del formattatore, con il suo nome. Il default è lo stile di luna: due spazi, righe di 120 colonne e virgolette doppie. `exclude` è un array di pattern glob dei file che `luna fmt` salta. `sort_requires` (`true` o `false`, default `true`) ordina il blocco iniziale di righe `local x = require("module")` per modulo.

| Flag | Valori | Default |
|---|---|---|
| `indent_style` | `space`, `tab` | `space` |
| `indent_size` | un numero intero, da 1 a 10000 | `2` |
| `tab_width` | un numero intero, da 1 a 10000 | `2` |
| `continuation_indent` | un numero intero, da 1 a 10000 | `2` |
| `max_line_length` | un numero intero, da 1 a 10000 | `120` |
| `quote_style` | `double`, `single`, `none` | `double` |
| `end_of_line` | `lf`, `crlf`, `cr`, `auto` | `lf` |
| `detect_end_of_line` | `true`, `false` | `false` |
| `insert_final_newline` | `true`, `false` | `true` |
| `table_separator_style` | `comma`, `semicolon` | `comma` |
| `trailing_table_separator` | `always`, `never`, `smart`, `keep` | `smart` |
| `call_arg_parentheses` | `always`, `keep`, `remove`, `remove_string_only`, `remove_table_only` | `always` |
| `break_table_list` | `smart`, `never`, `lazy` | `smart` |
| `remove_call_expression_list_finish_comma` | `true`, `false` | `true` |
| `space_around_table_field_list` | `true`, `false` | `true` |
| `space_before_function_open_parenthesis` | `true`, `false` | `false` |
| `space_before_function_call_open_parenthesis` | `true`, `false` | `false` |
| `space_before_closure_open_parenthesis` | `true`, `false` | `false` |
| `space_inside_function_call_parentheses` | `true`, `false` | `false` |
| `space_inside_function_param_list_parentheses` | `true`, `false` | `false` |
| `space_inside_square_brackets` | `true`, `false` | `false` |
| `space_around_table_append_operator` | `true`, `false` | `false` |
| `space_around_math_operator` | `true`, `false`, `no_space_asym` | `true` |
| `space_around_concat_operator` | `always`, `none`, `no_space_asym` | `always` |
| `space_around_logical_operator` | `true`, `false` | `true` |
| `space_after_comma` | `true`, `false` | `true` |
| `space_after_comma_in_for_statement` | `true`, `false` | `true` |
| `space_before_inline_comment` | `keep` o un numero di spazi | `1` |
| `space_after_comment_dash` | `true`, `false` | `false` |
| `align_continuous_assign_statement` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_rect_table_field` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_inline_comment` | `true`, `false` | `false` |
| `align_function_params` | `true`, `false` | `false` |
| `align_call_args` | `true`, `false` | `false` |
| `align_array_table` | `true`, `false`, `contain_curly` | `false` |
| `align_if_branch` | `true`, `false` | `false` |
| `line_space_after_function_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `fixed(2)` |
| `line_space_around_block` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `fixed(1)` |
| `line_space_after_local_or_assign_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_if_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_for_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_while_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_do_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_repeat_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_expression_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_comment` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `end_statement_with_semicolon` | `keep`, `always`, `never`, `replace_with_newline`, `same_line` | `never` |
| `remove_leading_zero_in_float` | `true`, `false` | `false` |
| `keep_indents_on_empty_lines` | `true`, `false` | `false` |
| `auto_collapse_lines` | `true`, `false` | `false` |

Per esempio, per usare le tabulazioni e 100 colonne:

```toml
[fmt]
indent_style = "tab"
max_line_length = 100
```

Vedi [Formattare il codice](../guides/format.md) per come si applicano le opzioni.

## `[doc]`

Impostazioni di `luna doc`: il sito che costruisce e dove puntano i suoi nomi.

| Chiave | Tipo | Default | Significato |
|---|---|---|---|
| `output` | percorso | `dist/doc` | La directory del sito. |
| `title` | stringa | il nome del pacchetto | Il titolo del sito. |
| `logo` | percorso | nessuno | Un'immagine nella barra in alto. È anche l'icona, a meno che non sia impostato `favicon`. |
| `favicon` | percorso | nessuno | L'icona del sito. |
| `accent` | `#rrggbb` | nessuno | Il colore di accento. I colori chiari e scuri ne derivano. |
| `theme` | tabella | nessuno | I colori del sito, per nome: vedi [`[doc.theme]`](#doctheme). |
| `css` | percorso | nessuno | Un foglio di stile aggiunto dopo quello di luna. |
| `fonts` | `luna` o `system` | `luna` | I font del sito. |
| `guides` | percorso | `docs` | La directory delle pagine delle guide. |
| `source` | stringa | nessuno | Un URL con `{path}` e `{line}` per i link "source". |
| `std_url` | stringa | nessuno | Dove puntano i nomi di @std. |
| `language` | `en`, `es`, `pt`, `fr`, `it`, `ro` o `ca` | `en` | La lingua dell'interfaccia del sito e delle guide. Le traduzioni delle guide (`name.es.md`) si costruiscono sotto `es/`: vedi [Tradurre le guide](../guides/document.md#traduci-le-guide). È anche la lingua dei titoli che `luna doc` aggiunge nel terminale e in Markdown (`## Funzioni`). |
| `exclude` | array di stringhe | `[]` | I moduli che il sito lascia fuori. |
| `private` | booleano | `false` | `true` documenta anche gli elementi privati. |
| `links` | tabella di URL | `{}` | I siti di altri progetti, per nome: `links = { penlight = "https://example.com/penlight/" }`. |
| `examples` | array di percorsi | `["examples", "tests"]` | Dove `luna doc` trova le chiamate di ogni funzione. |

Vedi [Documentare il codice](../guides/document.md).

### `[doc.theme]`

I colori del sito. `[doc.theme]` imposta il tema chiaro e `[doc.theme.dark]` quello scuro. Ogni valore è un colore come `#rgb`, `#rrggbb` o `#rrggbbaa`. Un nome che non compare mantiene il colore di luna:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"
text = "#333333"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
text = "#f8f8f2"
keyword = "#bd93f9"
string = "#f1fa8c"
```

| Nome | Che cosa colora |
|---|---|
| `background` | La pagina. |
| `text` | Il testo. |
| `muted` | Il testo secondario: le pagine della barra laterale, le etichette. |
| `border` | Le linee e i bordi dei riquadri. |
| `accent` | I titoli e le firme. |
| `accent_hover` | L'accento sotto il puntatore. |
| `link` | Ogni link, e la pagina corrente della barra laterale. |
| `link_hover` | Un link sotto il puntatore. |
| `sidebar` | La barra laterale. |
| `sidebar_hover` | Una pagina della barra laterale sotto il puntatore. |
| `card` | I riquadri di funzioni e tabelle. |
| `code` | I blocchi di codice. |
| `inline_code` | Il codice dentro una frase. |
| `scrollbar` | Le barre di scorrimento. |
| `keyword` | Le parole chiave nel codice (`local`, `function`, `if`). |
| `string` | Le stringhe nel codice. |
| `comment` | I commenti nel codice. |
| `number` | I numeri, `true`, `false` e `nil` nel codice. |
| `function` | I nomi di funzione nel codice, i comandi nel codice di shell, le chiavi in TOML. |
| `type` | I tipi nelle firme e nel codice. |
| `operator` | Gli operatori nel codice. |
| `annotation` | I tag `---@` nei commenti Lua. |

Il selettore del lettore tra chiaro e scuro continua a funzionare: sceglie uno dei due temi.

## Errori in Luna.toml

Luna controlla l'intero file prima di eseguire un comando. Ogni problema è un errore con un codice:

| Codice | Problema | Messaggio di esempio |
|---|---|---|
| `E0601` | Il file non è TOML valido. | `error[E0601]: missing right-bracket` |
| `E0602` | Una tabella o una chiave è sconosciuta. | `error[E0602]: Luna.toml: build.foo: unknown key` |
| `E0603` | Un valore ha il tipo sbagliato o è fuori intervallo. | `error[E0603]: Luna.toml: build.optimize: must be speed, size or debug` |
| `E0604` | Il nome del pacchetto non corrisponde al pattern. | `error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)` |
| `E0605` | La versione non è `MAJOR.MINOR.PATCH`. | `error[E0605]: Luna.toml: package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)` |
| `E0606` | Un percorso esce dal progetto o non è pulito. | `error[E0606]: Luna.toml: build.entry: must be a relative path inside the project, without . or .. components` |
| `E1002` | I task dipendono l'uno dall'altro in un cerchio. | `error[E1002]: Luna.toml: tasks.a.depends: dependency cycle: a → b → a` |
| `E1003` | `depends` nomina un task che non esiste. | `error[E1003]: Luna.toml: tasks.check.depends: tset is not a task` |
| `E1005` | Un task ha sia `script` sia `luna`. | `error[E1005]: Luna.toml: tasks.r: script and luna cannot both be set` |
| `E1006` | Un task non ha nulla da eseguire e nessun `depends`. | `error[E1006]: Luna.toml: tasks.check: has nothing to run: set script, luna or depends` |
| `E1008` | Il nome di un task non rispetta il pattern. | `error[E1008]: Luna.toml: tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)` |

I messaggi qui sopra sono copiati da esecuzioni di luna. Una tabella `[package]` mancante dà `error[E0603]: Luna.toml: package: required table`.

## Vedi anche

- [Il comando luna](cli.md): i flag che sostituiscono queste impostazioni.
- [Variabili d'ambiente](environment.md): le impostazioni che non appartengono a un progetto.

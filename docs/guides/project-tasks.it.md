---
title: Esegui i task di un progetto
order: 80
---

# Esegui i task di un progetto

Un progetto ripete alcuni lavori: generare un file, controllare tutto prima di un commit, costruire la release. Dai un nome a ogni lavoro in `Luna.toml` ed eseguilo con `luna task <nome>`. Luna esegue i task uno alla volta, senza shell, allo stesso modo su ogni sistema. Questa guida mostra come dichiarare i task, unirli, passare argomenti e leggere un fallimento.

## Dichiara un task

Un task è una tabella sotto `[tasks]`, e la sua chiave è il suo nome. Un task esegue un file Lua con `script`, oppure luna stesso con `luna`:

```toml
[tasks.gen]
desc = "Write build/version.txt"
script = "scripts/gen.lua"

[tasks.test]
desc = "Run the tests"
luna = ["test"]
```

`luna = ["test"]` esegue `luna test`. `script = "scripts/gen.lua"` esegue `luna run scripts/gen.lua`, dalla radice del progetto, quindi lo script vede gli stessi moduli del tuo `luna run`. Un task ha al massimo una tra le chiavi `script` e `luna`.

Esegui `luna task` senza nome per elencare i task, ordinati per nome. L'elenco mostra la `desc` di ciascuno:

```sh
luna task
```

```text
gen   Write build/version.txt
test  Run the tests
```

Esegui un task con il suo nome:

```sh
luna task gen
```

```text
▸ gen
```

Luna stampa l'intestazione `▸ gen` su stderr prima di ogni task. Il task usa l'input e l'output del terminale. Un nome usa lettere minuscole e cifre, con `_`, `:` e `-` dopo il primo carattere, e al massimo 64 caratteri: `db:seed` e `gen-docs` sono nomi validi. Un `desc` è una sola riga di testo, senza caratteri di controllo.

## Esegui prima altri task

`depends` elenca i task che girano prima di questo, nell'ordine scritto. Un task con solo `depends` è un gruppo: non esegue nulla da sé.

```toml
[tasks.check]
desc = "Generate, then test"
depends = ["gen", "test"]
```

Ogni task gira una sola volta, anche se più task dipendono da esso. Usa `--dry-run` per vedere l'ordine senza eseguire nulla:

```sh
luna task check --dry-run
```

```text
gen
test
check
```

Un gruppo stampa la sua intestazione quando arriva il suo turno, dopo i suoi `depends`. Nell'esempio, `check` stampa l'intestazione per ultimo.

## Esegui più task

Dai più nomi per eseguirli nell'ordine indicato. Un task già eseguito nella stessa chiamata non gira di nuovo, quindi `luna task gen check` esegue `gen` una sola volta:

```sh
luna task gen check
```

## Passa argomenti a un task

Metti gli argomenti dopo `--`. Vanno all'unico task che hai nominato, mai ai suoi `depends`:

```sh
luna task gen -- --fast
```

Un task `script` li legge in `arg` e `...`. Un task `luna` li riceve dopo i propri argomenti, quindi `luna task test -- --filter fs` esegue `luna test --filter fs`. Gli argomenti dopo `--` richiedono esattamente un nome di task (un nome ripetuto conta una volta), e quel task deve eseguire uno `script` o `luna`, non solo raggruppare altri. Altrimenti luna stampa un errore d'uso e termina con `2`.

## Imposta l'ambiente

`env` aggiunge variabili all'ambiente del task. Luna imposta `LUNA_TASK` al nome del task per ogni task, così uno script può sapere come è stato avviato:

```toml
[tasks.release]
desc = "Binaries for two targets"
depends = ["check"]
luna = ["build", "-t", "linux/amd64", "-t", "linux/arm64"]
env = { DEMO_RELEASE = "1" }
```

Uno script legge la variabile con [`env.get`]:

```lua no-run
local env = require("@std.env")

print(env.get("LUNA_TASK")) --> "gen"
```

Il task vede anche le variabili del processo che ha avviato `luna task`. Un task non può eseguire un programma del sistema. Se un lavoro ne ha bisogno, avvialo da uno `script` con [`@std.process`]. Luna imposta anche `LUNA_TASK_STACK` con i task in esecuzione, ciascuno con la radice del suo progetto, e `env` non può cambiarla né cambiare `LUNA_TASK`. Un task che avvia di nuovo `luna task` non può raggiungere un task dello stesso progetto già in esecuzione: luna lo rifiuta con `E1002` e mostra il percorso. Questo protegge dalla ricorsione accidentale, tramite luna e `Luna.toml`; uno script che cancella la variabile (con `env` o `clear_env` per il programma che avvia) è lasciato a sé stesso.

## Leggi un fallimento

Il primo task che fallisce ferma l'esecuzione. Luna stampa l'errore `E1007` e termina con il codice di uscita del task stesso, quindi uno script o un job di CI vede lo stesso numero:

```sh
luna task check
echo "exit code: $?"
```

```text
▸ gen
error[E1007]: task gen failed: exited with code 3
   = note: `luna --explain E1007`
exit code: 3
```

Un task ucciso da un segnale termina l'esecuzione con `128` più il numero del segnale. Anche questi errori hanno un codice:

| Codice | Problema |
|---|---|
| `E1001` | Un nome non è un task. Il messaggio suggerisce il nome più vicino. |
| `E1002` | I task dipendono l'uno dall'altro in un cerchio. Il messaggio mostra il cerchio intero. È anche l'errore di un task che avvia di nuovo `luna task` e raggiungerebbe un task già in esecuzione. |
| `E1003` | `depends` nomina un task che non esiste. |
| `E1004` | Il file di `script` non esiste quando il task sta per girare. |
| `E1005` | Un task ha sia `script` sia `luna`. |
| `E1006` | Un task non ha nulla da eseguire e nessun `depends`. |
| `E1007` | Un task è fallito. |
| `E1008` | Un nome non rispetta il modello. |

Luna controlla l'intera tabella `[tasks]` quando carica `Luna.toml`, per ogni comando. Un errore di battitura in `depends` o un cerchio è un errore prima che giri qualsiasi task. Un task precedente può creare un file di `script`, quindi un file mancante è un errore solo quando il suo task sta per girare.

## Ferma con Ctrl-C

Premi Ctrl-C per fermare un task. Luna invia il segnale al task e a tutto ciò che il task ha avviato, e i task successivi non girano. `luna task` termina con lo stesso segnale, quindi una shell mostra il codice di uscita `130` per Ctrl-C. Un task può leggere la tastiera o cambiare la modalità del terminale: luna gli dà il terminale mentre gira.

## Parti da un nuovo progetto

`luna init` scrive un task `check` con le parti `fmt`, `lint` e `test`. Esegui `luna task check` prima di un commit per controllare il formato, i lint e i test con un solo comando.

## Vedi anche

- [Luna.toml](../reference/toml.md): le chiavi di `[tasks]`, con i loro tipi e le loro regole.
- [Il comando luna](../reference/cli.md): le opzioni di `luna task`.
- [Configura un progetto](config.md): le altre impostazioni di `Luna.toml`.

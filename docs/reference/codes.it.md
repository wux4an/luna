---
title: Codici di errore e di lint
order: 50
---

# Codici di errore e di lint

Ogni messaggio che stampa luna ha un codice, come `E0299` o `L1002`. Un codice mantiene il suo significato per sempre. Un nome, come `unchecked-result`, indica la stessa cosa, e luna lo accetta ovunque accetta un codice.

## I tre tipi

| Prefisso | Tipo | Significato |
|---|---|---|
| `E` | Errore | Luna si ferma. |
| `W` | Avviso | Luna lo segnala e continua. |
| `L` | Lint | Trovato dal linter di `luna lint`. Il suo livello dice se è un errore, un avviso o silenzioso. |

Il numero ha quattro cifre. La prima cifra raggruppa i codici di un'area. Per esempio, da `E0201` a `E0299` ci sono gli errori di un programma in esecuzione, e da `L1000` a `L1054` i lint del gruppo di correttezza.

## Livelli dei lint

Un lint ha uno di tre livelli: `allow` (silenzioso), `warn` (un avviso) o `deny` (un errore, che fa terminare `luna lint` con `1`). Ogni gruppo ha un livello predefinito:

| Gruppo | Livello predefinito | Cosa trova |
|---|---|---|
| `correctness` | `deny` | Codice che fallisce o si comporta male durante l'esecuzione. |
| `suspicious` | `warn` | Codice che probabilmente è sbagliato. |
| `style` | `warn` | Codice che funziona ma si legge male. |
| `complexity` | `warn` | Codice che si può semplificare. |
| `perf` | `warn` | Codice lento senza motivo. |
| `pedantic` | `allow` | Controlli rigorosi di cui la maggior parte del codice non ha bisogno. |
| `annotations` | `warn` | Errori nelle annotazioni `---@`. |
| `doc` | `warn` | Problemi nei commenti di documentazione e nelle guide. |

Cambia un livello nella tabella [`[lint.levels]`](toml.md), o con `-A`, `-W` e `-D` sulla riga di comando. Vedi [Configurare il linter](../guides/lint.md).

## Cercare un codice

Esegui `luna --explain` con un codice o un nome. Stampa che cosa significa il codice, un esempio e la correzione:

```sh
luna --explain E0299
```

```text
E0299 error-raised: an error the program raised itself (`error(...)`)

The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.
...

```

La spiegazione di un lint funziona allo stesso modo. Con il suo nome:

```sh
luna --explain unchecked-result
```

```text
L2050 unchecked-result: the `nil, message, code` of an @std function is dropped

@std functions that can fail return `nil, message, code`
(internals/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.
...
```

Per elencare ogni lint con il suo gruppo e il suo livello predefinito, esegui `luna lint --list`. L'elenco completo dei codici, con un esempio e una correzione per ciascuno, si trova in `internals/errors.md` nel repository.

## Vedi anche

- [Risoluzione dei problemi](../help/troubleshooting.md): i messaggi che vedrai più spesso e che cosa fare.
- [Il comando luna](cli.md): i flag di `luna lint` e di `luna --explain`.

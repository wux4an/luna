---
title: Formati di dati
order: 20
---

# Formati di dati

Questi moduli leggono e scrivono i formati che i programmi si scambiano e conservano. Ognuno legge un testo in valori Lua, e scrive i valori Lua di nuovo nel testo.

| Modulo | A cosa serve |
|---|---|
| [`@std.json`] | JSON, con JSON Lines e interi esatti. |
| [`@std.toml`] | Documenti TOML, come quelli dei file di configurazione. |
| [`@std.yaml`] | Documenti YAML, con lo schema core di YAML 1.2. |
| [`@std.xml`] | Documenti XML: analizzarli, scriverli e trovare elementi. |
| [`@std.ini`] | File INI, con le loro sezioni e chiavi. |
| [`@std.csv`] | Righe e record CSV, con una riga di intestazione. |
| [`@std.dotenv`] | File `.env` con righe `NOME=valore`. |
| [`@std.serialize`] | Valori Lua come sorgente Lua, e viceversa, in un ordine deterministico. |
| [`@std.schema`] | Verifica che un valore abbia la forma che una descrizione indica. |
| [`@std.markdown`] | Markdown come albero di sintassi o come HTML, con front matter. |
| [`@std.html`] | Analizza HTML come fa un browser, ed effettua l'escape del testo per una pagina HTML. |

Decodificare un testo non valido restituisce `nil`, un messaggio e un codice. Codificare un valore che il formato non può contenere solleva un errore. Per esempio, [`json.encode`] rifiuta `math.huge`, perché JSON non ha l'infinito.

## Vedi anche

- [Leggi i file di configurazione](../guides/settings.md): lettura di file TOML, YAML, JSON e `.env`.
- [Analizza il testo](../guides/parsing.md): lettura di CSV e Markdown.

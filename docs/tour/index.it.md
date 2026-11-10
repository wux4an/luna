---
title: Un tour di Lua
order: 20
---

# Un tour di Lua

Questo tour insegna tutto il linguaggio Lua 5.1 che esegue luna. È pensato per chi conosce un altro linguaggio di programmazione e non ha mai usato Lua. Alla fine saprai leggere e scrivere qualsiasi programma Lua 5.1, e saprai come si comporta ogni funzionalità.

Ogni pagina contiene piccoli esempi con i risultati mostrati. Eseguili, modificali e guarda che cosa succede. Ogni pagina si regge da sola, quindi puoi leggerle in qualsiasi ordine, ma l'ordine qui sotto parte dalle basi e costruisce passo passo.

Luna esegue Lua 5.1. Le versioni successive di Lua aggiungono funzionalità che Lua 5.1 non ha, quindi il codice scritto per quelle versioni potrebbe non funzionare qui. La pagina [Trappole di Lua 5.1](gotchas.md) elenca le differenze che sorprendono di più.

Per eseguire un esempio, salvalo in un file e passa il file a `luna run`:

```sh
luna run example.lua
```

Le pagine seguono quest'ordine:

1. [Valori e tipi](values.md)
2. [Variabili, ambito e operatori](variables.md)
3. [Tabelle](tables.md)
4. [Funzioni](functions.md)
5. [Controllo di flusso e cicli](control.md)
6. [Stringhe e pattern](strings.md)
7. [Errori](errors.md)
8. [Moduli e require](modules.md)
9. [Metatabelle e oggetti](objects.md)
10. [Coroutine](coroutines.md)
11. [Trappole di Lua 5.1](gotchas.md)

Il comando `luna --tour` serve sul tuo computer la documentazione di luna, incluso questo tour.

Avanti: [Valori e tipi](values.md).

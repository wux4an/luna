---
title: Il tuo primo programma
order: 20
---

# Il tuo primo programma

Alla fine eseguirai uno script Lua con `luna run`. Leggerai anche un errore che luna spiega.

1. Crea un file chiamato `hello.lua` con questa riga:

   ```lua
   print("Hello, world!")  --> Hello, world!
   ```

   Il commento dopo `-->` mostra che cosa stampa la riga. Puoi tenerlo o toglierlo.

2. Esegui lo script.

   ```sh
   luna run hello.lua
   ```

   ```text
   Hello, world!
   ```

3. Fai un errore di proposito. Scrivi male `print` come `prnt`, in un file chiamato `typo.lua`:

   ```sh
   echo 'prnt("Hello, world!")' > typo.lua
   luna run typo.lua
   ```

   ```text
   error[E0201]: attempt to call global 'prnt' (a nil value)
     --> typo.lua:1:1
      |
    1 | prnt("Hello, world!")
      | ^^^^
      |
      = note: `luna --explain E0201`
   stack traceback:
   	typo.lua:1: in main chunk
   ```

   La prima riga dà il codice dell'errore, `E0201`, e che cosa è andato storto. La freccia indica il nome che è nil.

4. Chiedi a luna che cosa significa il codice.

   ```sh
   luna --explain E0201
   ```

   ```text
   E0201 call-nil: a call of a variable that holds nil
   ```

   Il resto dell'output mostra un esempio dell'errore e la sua correzione: chiama un nome che esiste.

Ogni errore di luna ha un codice come questo. [Codici di errore](../concepts/errors.md) spiega le famiglie di codici.

Avanti: [Il tuo primo progetto](project.md).

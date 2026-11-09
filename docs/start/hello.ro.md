---
title: Primul tău program
order: 20
---

# Primul tău program

Până la final rulezi un script Lua cu `luna run`. Citești și o eroare pe care luna o explică.

1. Creează un fișier numit `hello.lua` cu această linie:

   ```lua
   print("Hello, world!")  --> Hello, world!
   ```

   Comentariul de după `-->` arată ce afișează linia. Poți să-l păstrezi sau să-l scoți.

2. Rulează scriptul.

   ```sh
   luna run hello.lua
   ```

   ```text
   Hello, world!
   ```

3. Greșește intenționat. Scrie greșit `print` ca `prnt`, într-un fișier numit `typo.lua`:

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

   Prima linie arată codul erorii, `E0201`, și ce a mers prost. Săgeata arată numele care este nil.

4. Întreabă luna ce înseamnă codul.

   ```sh
   luna --explain E0201
   ```

   ```text
   E0201 call-nil: a call of a variable that holds nil
   ```

   Restul ieșirii arată un exemplu al greșelii și corectura ei: apelează un nume care există.

Fiecare eroare de la luna are un cod ca acesta. [Codurile de eroare](../concepts/errors.md) explică familiile de coduri.

Urmează: [Primul tău proiect](project.md).

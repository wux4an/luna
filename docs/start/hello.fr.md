---
title: Votre premier programme
order: 20
---

# Votre premier programme

À la fin, vous lancez un script Lua avec `luna run`. Vous lisez aussi une erreur que luna explique.

1. Créez un fichier nommé `hello.lua` avec cette ligne :

   ```lua
   print("Hello, world!")  --> Hello, world!
   ```

   Le commentaire après `-->` montre ce que la ligne affiche. Gardez-le ou retirez-le.

2. Lancez le script.

   ```sh
   luna run hello.lua
   ```

   ```text
   Hello, world!
   ```

3. Faites une erreur exprès. Écrivez `prnt` au lieu de `print`, dans un fichier nommé `typo.lua` :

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

   La première ligne donne le code d'erreur, `E0201`, et ce qui a mal tourné. La flèche pointe vers le nom qui vaut nil.

4. Demandez à luna ce que le code signifie.

   ```sh
   luna --explain E0201
   ```

   ```text
   E0201 call-nil: a call of a variable that holds nil
   ```

   Le reste de la sortie montre un exemple de l'erreur et sa correction : appeler un nom qui existe.

Chaque erreur de luna a un code comme celui-ci. [Codes d'erreur](../concepts/errors.md) explique les familles de codes.

Suite : [Votre premier projet](project.md).

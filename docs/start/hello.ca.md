---
title: El primer programa
order: 20
---

# El primer programa

Al final executeu un script Lua amb `luna run`. També llegireu un error que luna explica.

1. Creeu un fitxer anomenat `hello.lua` amb aquesta línia:

   ```lua
   print("Hello, world!")  --> Hello, world!
   ```

   El comentari després de `-->` mostra què imprimeix la línia. Podeu mantenir-lo o treure'l.

2. Executeu el script.

   ```sh
   luna run hello.lua
   ```

   ```text
   Hello, world!
   ```

3. Cometeu un error a propòsit. Escriviu mal `print` com `prnt`, en un fitxer anomenat `typo.lua`:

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

   La primera línia dona el codi d'error, `E0201`, i què ha fallat. La fletxa apunta al nom que és nil.

4. Pregunteu a luna què significa el codi.

   ```sh
   luna --explain E0201
   ```

   ```text
   E0201 call-nil: a call of a variable that holds nil
   ```

   La resta de la sortida mostra un exemple de l'error i la seva solució: cridar un nom que existeix.

Cada error de luna té un codi com aquest. [Codis d'error](../concepts/errors.md) explica les famílies de codis.

Següent: [El primer projecte](project.md).

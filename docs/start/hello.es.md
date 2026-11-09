---
title: Tu primer programa
order: 20
---

# Tu primer programa

Al terminar ejecutarás un script de Lua con `luna run`. También leerás un error que luna explica.

1. Crea un archivo llamado `hello.lua` con esta línea:

   ```lua
   print("Hello, world!")  --> Hello, world!
   ```

   El comentario después de `-->` muestra lo que imprime la línea. Puedes conservarlo o quitarlo.

2. Ejecuta el script.

   ```sh
   luna run hello.lua
   ```

   ```text
   Hello, world!
   ```

3. Comete un error a propósito. Escribe mal `print` como `prnt`, en un archivo llamado `typo.lua`:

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

   La primera línea da el código de error, `E0201`, y lo que salió mal. La flecha apunta al nombre que es `nil`.

4. Pide a luna lo que significa el código.

   ```sh
   luna --explain E0201
   ```

   ```text
   E0201 call-nil: a call of a variable that holds nil
   ```

   El resto de la salida muestra un ejemplo del error y su solución: llama a un nombre que existe.

Cada error de luna tiene un código como este. [Códigos de error](../concepts/errors.md) explica las familias de códigos.

Siguiente: [Tu primer proyecto](project.md).

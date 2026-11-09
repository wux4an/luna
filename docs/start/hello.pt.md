---
title: Seu primeiro programa
order: 20
---

# Seu primeiro programa

Ao final, você roda um script Lua com `luna run`. Você também lê um erro que o luna explica.

1. Crie um arquivo chamado `hello.lua` com esta linha:

   ```lua
   print("Hello, world!")  --> Hello, world!
   ```

   O comentário depois de `-->` mostra o que a linha imprime. Mantenha-o ou deixe-o de fora.

2. Rode o script.

   ```sh
   luna run hello.lua
   ```

   ```text
   Hello, world!
   ```

3. Cometa um erro de propósito. Escreva `print` errado como `prnt`, num arquivo chamado `typo.lua`:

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

   A primeira linha mostra o código do erro, `E0201`, e o que deu errado. A seta aponta para o nome que é nil.

4. Pergunte ao luna o que o código significa.

   ```sh
   luna --explain E0201
   ```

   ```text
   E0201 call-nil: a call of a variable that holds nil
   ```

   O resto da saída mostra um exemplo do erro e a correção: chame um nome que existe.

Todo erro do luna tem um código como este. [Códigos de erro](../concepts/errors.md) explica as famílias de códigos.

Próximo: [Seu primeiro projeto](project.md).

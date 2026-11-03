---
title: Your first program
order: 20
---

# Your first program

By the end you run a Lua script with `luna run`. You also read an error that luna explains.

1. Create a file named `hello.lua` with this line:

   ```lua
   print("Hello, world!")  --> Hello, world!
   ```

   The comment after `-->` shows what the line prints. Keep it or leave it out.

2. Run the script.

   ```sh
   luna run hello.lua
   ```

   ```text
   Hello, world!
   ```

3. Make a mistake on purpose. Misspell `print` as `prnt`, in a file named `typo.lua`:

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

   The first line gives the error code, `E0201`, and what went wrong. The arrow points at the name that is nil.

4. Ask luna what the code means.

   ```sh
   luna --explain E0201
   ```

   ```text
   E0201 call-nil: a call of a variable that holds nil
   ```

   The rest of the output shows an example of the mistake and its fix: call a name that exists.

Every error from luna has a code like this one. [Error codes](../concepts/errors.md) explains the families of codes.

Next: [Your first project](project.md).

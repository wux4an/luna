---
title: Un solo binario
order: 10
---

# Un solo binario

Luna es un solo ejecutable. Contiene la máquina virtual de Lua 5.1, la biblioteca estándar, la línea de comandos y un compilador completo de C y C++. El compilador es Clang, con LLVM para generar el código y LLD para enlazarlo. El archivo ocupa unos 257 MiB, y la mayor parte es el compilador.

Luna se construye en dos capas. La capa frontal es C y Lua: la máquina virtual, los módulos de `@std` y los comandos. La capa trasera es C++: el compilador, construido una sola vez a partir de fuentes fijadas. Las dos capas se comunican mediante una interfaz pequeña de C que pasa listas de argumentos simples. Ningún tipo de C++ cruza esa interfaz.

## Por qué no usa herramientas del host

Luna nunca llama a un programa instalado en tu máquina. No necesita `cc`, `ld`, `ar` ni un `PATH`. Puedes comprobarlo ejecutando el compilador con un entorno vacío:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

El compilador dentro de luna planifica su trabajo como lo hace Clang. Cada paso de compilación vuelve a ejecutar luna, en un modo que compila un solo archivo. El paso de enlazado ejecuta LLD, que también está dentro de luna. El compilador nunca ejecuta ningún otro programa.

La alternativa es el diseño habitual, en el que un controlador de compilación llama al `cc`, `ld` y `ar` del sistema. Ese diseño da un ejecutable pequeño y aprovecha las herramientas que ya tienes. Pero también significa que la salida depende de lo que esté instalado, y que cada máquina debe tener las versiones correctas antes de compilar nada. Luna eligió el otro lado. Las mismas fuentes dan los mismos bytes, sin importar la ruta del proyecto ni el directorio desde el que compiles.

## El costo

El ejecutable es grande. Lo compilas una vez, desde el código fuente, con xmake y Docker. Después, no necesita nada más para funcionar: consérvalo junto con su directorio `lib/` y funcionará. La primera compilación de un programa para un target puede tardar minutos, porque luna compila para ese target cada módulo estándar que usa el programa. Las compilaciones posteriores reutilizan la caché.

## Las partes del binario

- **La máquina virtual y los comandos.** El comando `luna` es un programa de Lua construido sobre `@std.cli`, así que su ayuda y sus errores coinciden con los de la biblioteca estándar.
- **El compilador.** `luna cc` y `luna c++` aceptan las opciones de Clang. `luna ar`, `ranlib`, `nm`, `objcopy`, `strip` y `readelf` son las herramientas de LLVM con los mismos argumentos.
- **Los datos.** Los paquetes de target, con la biblioteca C y las cabeceras de cada target, son archivos junto al ejecutable, en `lib/luna/`. Luna los encuentra desde su propia ubicación, así que un enlace simbólico a `luna` también funciona.

Consulta también: [Ejecutar y compilar](runtime.md) para saber cómo tu programa se convierte en un binario, y [Un compilador de C dentro](../curiosities/compiler.md) para el compilador.

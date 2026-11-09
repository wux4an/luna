---
title: Glosario
order: 40
---

# Glosario

Las palabras que usa luna, con su significado en la documentación de luna.

| Término | Significado |
|---|---|
| binario | Un ejecutable que hace `luna build`. Ejecuta un programa, con el runtime de Lua dentro. |
| bytecode | La forma compilada de un archivo de Lua, que luna ejecuta y guarda en cada binario. |
| caché | El directorio donde `luna build` guarda el runtime compilado y los módulos de @std. Consulta [Variables de entorno](../reference/environment.md). |
| fragmento | Un trozo de código de Lua que se carga y se ejecuta como una sola unidad. |
| código | El identificador que luna imprime con cada mensaje, como `E0299` o `L1002`. Consulta [Códigos de error y de lint](../reference/codes.md). |
| prueba de documentación | Un ejemplo en un comentario de documentación o en una guía, que luna ejecuta como prueba. |
| entrada | El script que inicia `luna run`, o que `luna build` convierte en un binario. |
| convención de errores | La forma en que una función de `@std` informa de un fallo: devuelve `nil`, un mensaje y un código. |
| guía | Una página del sitio de documentación, escrita en Markdown en el directorio `docs/`. |
| elemento | Una función, un valor, un tipo o un método documentado por `luna doc`. |
| nivel | Lo estricto que es un lint: `allow` no muestra nada, `warn` es una advertencia y `deny` es un error. |
| lint | Una comprobación que hace `luna lint` sobre el código de Lua. |
| LuaLS | El servidor de lenguaje de Lua que luna ejecuta para sus lints, formato, documentación y soporte del editor. Viene con luna. |
| módulo | Un archivo de Lua que carga `require`, o un módulo estándar de `@std`. |
| módulo mixto | Un módulo de @std con una API de Lua sobre un núcleo nativo. El núcleo hace el trabajo que Lua no puede hacer bien. |
| proyecto | Un directorio con un archivo `Luna.toml`. |
| raíz | El directorio de un proyecto: el directorio más cercano que contiene `Luna.toml`. Los nombres de módulo son relativos a él. |
| script | Un archivo de Lua que ejecuta `luna run`. |
| binario estático | Un ejecutable que no necesita una biblioteca compartida en la máquina donde se ejecuta. Luna los compila con la biblioteca C musl. |
| target | El sistema operativo y la CPU para los que se compila un binario, como `linux/arm64`. Consulta [Targets y modos de optimización](../reference/targets.md). |
| tarea | Una unidad de trabajo que [`@std.async`] ejecuta mientras otras tareas esperan. |
| triple | Un target escrito como `cpu-vendor-os-environment`, como `aarch64-unknown-linux-musl`. |

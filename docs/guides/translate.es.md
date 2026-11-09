---
title: Traducir un programa
order: 230
---

# Traducir un programa

[`@std.i18n`] traduce los mensajes de un programa. Un mensaje está escrito en inglés en el código, y un catálogo da su traducción para cada idioma. El traductor elige el idioma que le da el entorno, y usa la forma plural que necesita ese idioma. Esta guía construye un traductor con un catálogo en español, y muestra qué pasa cuando falta un texto.

## Escribir un catálogo

Un catálogo asocia una etiqueta de idioma con una tabla. Las claves de esa tabla son los textos en inglés, y los valores son sus traducciones. Un valor con la forma `{name}` es un marcador que el código rellena:

```lua
local i18n = require("@std.i18n")

local catalogs = {
  es = {
    ["Hello, {name}!"] = "¡Hola, {name}!",
  },
}

local t = i18n.new(catalogs, { locale = { "es" } })
t("Hello, {name}!", { name = "Ana" }) --> "¡Hola, Ana!"
```

La opción `locale` define el idioma. Sin ella, [`i18n.new`] usa el idioma del entorno, de `LC_ALL`, `LC_MESSAGES` o `LANG`. Defínelo en las pruebas para que su salida no cambie según la máquina.

## Traducir un mensaje con un número

Un mensaje con un número necesita una forma plural, porque los idiomas cuentan de forma distinta. Una entrada de catálogo para un plural es una tabla con las categorías de CLDR, como `one` y `other`. `t.plural` elige la categoría del número:

```lua
local i18n = require("@std.i18n")

local catalogs = {
  es = {
    ["{n} file"] = { one = "{n} archivo", other = "{n} archivos" },
  },
}

local t = i18n.new(catalogs, { locale = { "es" } })
t.plural("{n} file", "{n} files", 1, { n = 1 }) --> "1 archivo"
t.plural("{n} file", "{n} files", 3, { n = 3 }) --> "3 archivos"
```

Las categorías siguen las reglas CLDR de cada idioma. El ruso, por ejemplo, tiene una categoría `few` aparte para el 3:

```lua
local i18n = require("@std.i18n")

i18n.plural("ru", 1) --> "one"
i18n.plural("ru", 3) --> "few"
i18n.plural("ru", 5) --> "many"
```

## Mantener el texto original cuando falta una traducción

Un texto sin traducción se muestra en su forma inglesa. El programa sigue funcionando, y el texto que falta es fácil de encontrar: [`i18n.check`] lista las entradas que faltan o que no se usan. Así, un mensaje nunca aparece en blanco.

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = {} }, { locale = { "es" } })
t("Goodbye") --> "Goodbye"
```

## Elegir el idioma de un programa

Lee el idioma de los ajustes del programa, o del entorno. Pasa la lista de idiomas, por orden de preferencia, y el traductor usa el primero que tenga un catálogo:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = { ["Yes"] = "Sí" }, fr = { ["Yes"] = "Oui" } }, {
  locale = { "pt-BR", "fr", "es" },
})
t("Yes") --> "Oui"
```

## Qué puede salir mal

- Una traducción con un marcador que el texto en inglés no tiene se muestra tal cual está escrita. Usa los mismos marcadores en todos los idiomas.
- Una forma plural que el catálogo no tiene muestra el texto original, con el número ya rellenado.
- Un texto construido en tiempo de ejecución, como `"Hello, " .. name`, no lo encuentra [`i18n.check`]. Escribe el mensaje completo con un marcador.

## Ver también

- [`@std.i18n`]: el idioma y las reglas de plural de cada idioma.
- [Renderizar texto y HTML](templates.md): plantillas que también usan texto traducido.

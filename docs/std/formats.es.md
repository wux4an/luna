---
title: Formatos de datos
order: 20
---

# Formatos de datos

Estos módulos leen y escriben los formatos que los programas intercambian y guardan. Cada uno lee un texto y lo convierte en valores de Lua, y escribe valores de Lua de vuelta en el texto.

| Módulo | Para qué sirve |
|---|---|
| [`@std.json`] | JSON, con JSON Lines y enteros exactos. |
| [`@std.toml`] | Documentos TOML, como los archivos de configuración. |
| [`@std.yaml`] | Documentos YAML, con el esquema núcleo de YAML 1.2. |
| [`@std.xml`] | Documentos XML: analízalos, escríbelos y busca elementos. |
| [`@std.ini`] | Archivos INI, con sus secciones y claves. |
| [`@std.csv`] | Filas y registros CSV, con una fila de encabezado. |
| [`@std.dotenv`] | Archivos `.env` de líneas `NAME=value`. |
| [`@std.serialize`] | Valores de Lua como código fuente de Lua, y de vuelta, en un orden determinista. |
| [`@std.schema`] | Comprueba que un valor tiene la forma que indica una descripción. |
| [`@std.markdown`] | Markdown como árbol de sintaxis o como HTML, con front matter. |
| [`@std.html`] | Analiza HTML como lo hace un navegador, y escapa texto para una página HTML. |

Decodificar un texto que no es válido devuelve `nil`, un mensaje y un código. Codificar un valor que el formato no puede contener produce un error. Por ejemplo, [`json.encode`] rechaza `math.huge`, porque JSON no tiene infinito.

## Ver también

- [Lee archivos de configuración](../guides/settings.md): leer archivos TOML, YAML, JSON y `.env`.
- [Analiza texto](../guides/parsing.md): leer CSV y Markdown.

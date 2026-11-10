---
title: Configura tu editor
order: 40
---

# Configura tu editor

`luna lsp` es un servidor de lenguaje. Un editor que habla el Language Server Protocol lo inicia con el comando `luna lsp`, y luego el editor recibe los diagnósticos, el formateo y el autocompletado de luna. El editor no necesita ninguna otra configuración. Luna lee el resto del `Luna.toml` del proyecto, y no escribe nada en el proyecto.

Al terminar, tu editor mostrará los diagnósticos de luna mientras escribes. Las secciones de abajo cubren Helix, Neovim y VS Code.

## Qué recibe tu editor

- **Diagnósticos mientras escribes.** Tienen los códigos y niveles de `luna lint`. Define los niveles en `[lint]` de `Luna.toml`.
- **Formateo** con `luna fmt`, usando la sección `[fmt]` de `Luna.toml`. Las opciones de sangría del propio editor no se aplican.
- **Correcciones rápidas.** Cada corrección de `luna lint --fix` es una, y también lo son las acciones que ofrece LuaLS.
- **Autocompletado, información al pasar el puntero, ir a la definición, referencias, renombrar, ayuda de firma y pistas en línea.** Vienen de LuaLS, en todos los archivos del proyecto y en [`@std`](../std/index.md).
- **Plantillas** en archivos `.lt`, escritas con [`@std.template`]. El Lua dentro de las etiquetas `<% %>` funciona en las líneas y columnas de la propia plantilla. Las entradas tipadas (`---@param`) y los ayudantes (`---@helper`) también funcionan. Una etiqueta sin cerrar es un error de inmediato.
- **Los cambios en `Luna.toml` se aplican de inmediato,** sin reiniciar el servidor.

La raíz de un proyecto es el directorio que contiene `Luna.toml`, o el directorio que abre el editor.

## Helix

Añade el lenguaje y el servidor a `~/.config/helix/languages.toml`:

```toml
[[language]]
name = "lua"
roots = ["Luna.toml"]
auto-format = true
language-servers = ["luna-lsp"]

[[language]]
name = "lua-template"
scope = "text.html.luatemplate"
file-types = ["lt"]
grammar = "embedded-template"
injection-regex = "lua-template"
roots = ["Luna.toml"]
block-comment-tokens = { start = "<%#", end = "%>" }
indent = { tab-width = 2, unit = "  " }
language-servers = ["luna-lsp"]

[language-server.luna-lsp]
command = "luna"
args = ["lsp"]
```

Los archivos de plantilla usan la misma sintaxis que ERB y EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>` y `-%>`). La gramática tree-sitter `embedded-template` de Helix los analiza. Para el resaltado, el lenguaje de plantillas reutiliza las consultas de EJS para las etiquetas, e inyecta HTML y Lua. Crea `~/.config/helix/runtime/queries/lua-template/highlights.scm`:

```query
; inherits: ejs
```

Luego crea `~/.config/helix/runtime/queries/lua-template/injections.scm`:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Ejecuta `hx --health lua-template`. Debe listar `luna` y las consultas de resaltado.

## Neovim (0.11 o posterior)

Pon esto en tu configuración. Registra el tipo de archivo de plantilla, inicia `luna lsp` para los archivos Lua y de plantilla, y formatea cada búfer Lua con `luna fmt` al guardarlo:

```lua no-run
# local vim ---@type any
vim.filetype.add({ extension = { lt = "luatemplate" } })
-- Resaltado: el embedded_template de tree-sitter (`:TSInstall embedded_template html lua`)
-- y las inyecciones de abajo.
vim.treesitter.language.register("embedded_template", "luatemplate")

vim.lsp.config("luna", {
  cmd = { "luna", "lsp" },
  filetypes = { "lua", "luatemplate" },
  root_markers = { "Luna.toml", ".git" },
})
vim.lsp.enable("luna")

-- Da formato al guardar con luna fmt (a través del servidor).
vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*.lua",
  callback = function() vim.lsp.buf.format({ name = "luna" }) end,
})
```

Neovim busca las consultas por lenguaje, no por tipo de archivo. Por eso las inyecciones van en `~/.config/nvim/queries/embedded_template/injections.scm`. Este archivo reemplaza el que trae nvim-treesitter, así que los archivos ERB también reciben Lua inyectado. Las consultas aún no se han probado en Neovim. Son las de Helix:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Si también tienes `lua_ls` activo, desactívalo en los proyectos de luna. Ambos servidores informarían cada problema dos veces.

## VS Code

luna no publica una extensión. Sirve cualquier extensión que inicie un servidor de lenguaje desde un comando. Dale `luna lsp` como comando para el lenguaje `lua` y para los archivos `*.lt`. Asocia `*.lt` con un lenguaje propio, o con `html` para el resaltado.

Desactiva el servidor propio de la extensión de Lua (su opción `Lua.enable`) en los proyectos de luna. Si no, ambos servidores informan cada problema.

## HTML en las plantillas

`luna lsp` conoce el Lua dentro de una plantilla, pero no su HTML. Una petición fuera de las etiquetas no recibe respuesta. Para el HTML, asocia un servidor de lenguaje HTML a los archivos `.lt`, junto a `luna lsp`:

- Helix: `language-servers = ["luna-lsp", "vscode-html-language-server"]` en el lenguaje `lua-template`.
- Neovim: añade `"luatemplate"` a los `filetypes` de tu servidor HTML.

Siguiente: [Qué sigue](next.md).

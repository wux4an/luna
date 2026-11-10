---
title: Configurer votre éditeur
order: 40
---

# Configurer votre éditeur

`luna lsp` est un serveur de langage. Un éditeur qui parle le Language Server Protocol le lance avec la commande `luna lsp`, et l'éditeur reçoit alors les diagnostics, le formatage et la complétion de luna. L'éditeur n'a besoin d'aucun autre réglage. Luna lit le reste dans le `Luna.toml` du projet, et n'écrit rien dans le projet.

À la fin, votre éditeur affiche les diagnostics de luna pendant que vous tapez. Les sections ci-dessous couvrent Helix, Neovim et VS Code.

## Ce que reçoit votre éditeur

- **Des diagnostics pendant que vous tapez.** Ils ont les codes et les niveaux de `luna lint`. Réglez les niveaux dans `[lint]` de `Luna.toml`.
- **Le formatage** avec `luna fmt`, selon la section `[fmt]` de `Luna.toml`. Les options d'indentation de l'éditeur ne s'appliquent pas.
- **Des correctifs rapides.** Chaque correctif de `luna lint --fix` en est un, et c'est aussi le cas des actions que LuaLS propose.
- **La complétion, le survol, l'aller à la définition, les références, le renommage, l'aide à la signature et les indications en ligne.** Elles viennent de LuaLS, pour les fichiers du projet et pour [`@std`](../std/index.md).
- **Des gabarits** dans les fichiers `.lt`, écrits avec [`@std.template`]. Le Lua à l'intérieur des balises `<% %>` fonctionne aux lignes et colonnes du gabarit. Les entrées typées (`---@param`) et les helpers (`---@helper`) marchent aussi. Une balise laissée ouverte est aussitôt une erreur.
- **Les modifications de `Luna.toml` s'appliquent aussitôt,** sans redémarrer le serveur.

La racine d'un projet est le dossier qui contient `Luna.toml`, ou le dossier que l'éditeur ouvre.

## Helix

Ajoutez le langage et le serveur dans `~/.config/helix/languages.toml` :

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

Les fichiers de gabarit utilisent la même syntaxe que ERB et EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>` et `-%>`). La grammaire tree-sitter `embedded-template` de Helix les analyse. Pour la coloration, le langage de gabarit réutilise les requêtes EJS pour les balises, et il injecte du HTML et du Lua. Créez `~/.config/helix/runtime/queries/lua-template/highlights.scm` :

```query
; inherits: ejs
```

Puis créez `~/.config/helix/runtime/queries/lua-template/injections.scm` :

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Lancez `hx --health lua-template`. Il doit lister `luna` et les requêtes de coloration.

## Neovim (0.11 ou plus récent)

Mettez ceci dans votre configuration. Il enregistre le type de fichier des gabarits, lance `luna lsp` pour les fichiers Lua et de gabarit, et formate chaque tampon Lua avec `luna fmt` quand vous enregistrez :

```lua no-run
# local vim ---@type any
vim.filetype.add({ extension = { lt = "luatemplate" } })
-- Coloration : embedded_template de tree-sitter (`:TSInstall embedded_template html lua`)
-- et les injections ci-dessous.
vim.treesitter.language.register("embedded_template", "luatemplate")

vim.lsp.config("luna", {
  cmd = { "luna", "lsp" },
  filetypes = { "lua", "luatemplate" },
  root_markers = { "Luna.toml", ".git" },
})
vim.lsp.enable("luna")

-- Formater à l'enregistrement avec luna fmt (via le serveur).
vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*.lua",
  callback = function() vim.lsp.buf.format({ name = "luna" }) end,
})
```

Neovim cherche les requêtes par langage, et non par type de fichier. Les injections vont donc dans `~/.config/nvim/queries/embedded_template/injections.scm`. Ce fichier remplace celui que nvim-treesitter fournit, ainsi les fichiers ERB reçoivent aussi du Lua injecté. Les requêtes ne sont pas encore testées dans Neovim. Ce sont celles de Helix :

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Si `lua_ls` est aussi activé, désactivez-le dans les projets de luna. Les deux serveurs signaleraient chaque problème deux fois.

## VS Code

luna ne publie aucune extension. Toute extension qui lance un serveur de langage à partir d'une commande convient. Donnez-lui `luna lsp` comme commande pour le langage `lua` et pour les fichiers `*.lt`. Associez `*.lt` à un langage à lui, ou à `html` pour la coloration.

Désactivez le serveur propre de l'extension Lua (son réglage `Lua.enable`) dans les projets de luna. Sinon, les deux serveurs signalent chaque problème.

## HTML dans les gabarits

`luna lsp` comprend le Lua d'un gabarit, mais pas son HTML. Une requête hors des balises reçoit aucune réponse. Pour le HTML, attachez un serveur de langage HTML aux fichiers `.lt`, en plus de `luna lsp` :

- Helix : `language-servers = ["luna-lsp", "vscode-html-language-server"]` dans le langage `lua-template`.
- Neovim : ajoutez `"luatemplate"` aux `filetypes` de votre serveur HTML.

Suite : [Et ensuite](next.md).

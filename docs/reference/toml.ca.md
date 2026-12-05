---
title: Luna.toml
order: 20
---

# Luna.toml

`Luna.toml` marca un projecte. Luna el llegeix del directori més proper que en tingui un, primer el directori actual i després cadascun dels seus pares. El fitxer té set taules: `[package]`, `[build]`, `[test]`, `[tasks]`, `[lint]`, `[fmt]` i `[doc]`. Totes les taules i totes les claus són opcionals excepte `[package]`, el seu `name` i la seva `version`. Les taules i les claus desconegudes són errors.

Un fitxer complet amb els valors per defecte escrits:

```toml
[package]
name = "greeter"
version = "0.1.0"
description = "Greets people."

[build]
entry = "src/main.lua"
output = "dist"
optimize = "speed"
targets = ["linux/amd64"]
allow = []

[test]
paths = ["tests", "src"]
timeout = 60
jobs = 0
```

## `[package]`

El paquet és obligatori. El seu nom és el nom del projecte i del binari.

| Clau | Tipus | Per defecte | Significat |
|---|---|---|---|
| `name` | cadena | obligatori | El nom del paquet: `[a-z][a-z0-9_-]*`, com a màxim 64 caràcters. |
| `version` | cadena | obligatori | `MAJOR.MINOR.PATCH`, com `0.1.0`, amb un sufix opcional `-` o `+`. |
| `description` | cadena | cap | Una frase sobre el projecte. |
| `modules` | cadena | `"src"` | On són els mòduls d'un projecte biblioteca, per als projectes que en depenen. |

## `[build]`

Configuració de `luna build` en mode projecte. Les opcions de `luna build` la substitueixen.

| Clau | Tipus | Per defecte | Significat |
|---|---|---|---|
| `entry` | ruta o `false` | `src/main.lua` | El script d'entrada del programa. `false` vol dir que no hi ha programa: només corre l'script de compilació. |
| `output` | ruta | `dist` | El directori dels binaris. |
| `optimize` | `speed`, `size` o `debug` | `speed` | Per a què s'optimitza el binari. Vegeu [Objectius i modes d'optimització](targets.md). |
| `targets` | matriu de cadenes | `[]` | Els objectius per als quals compilar, com `"linux/arm64"`. Una llista buida vol dir aquesta màquina. |
| `script` | ruta o `false` | `build.lua` | L'script de compilació, que corre abans de la compilació. `false` no en corre cap. Vegeu [Executa codi abans de la compilació](../guides/build-script.md). |
| `allow` | matriu de cadenes | `[]` | Permisos que l'script té sense preguntar: `net`, `run:<nom>`, `env:<NOM>` i `read:<ruta>`. |

Una ruta és relativa al projecte i no pot contenir components `.` ni `..`.

## `[test]`

Configuració de `luna test`.

| Clau | Tipus | Per defecte | Significat |
|---|---|---|---|
| `paths` | matriu de rutes | `["tests", "src"]` | On busca `luna test` els fitxers de proves. |
| `timeout` | nombre enter de segons | `60` | El límit de temps de cada fitxer de proves. `0` vol dir sense límit. |
| `jobs` | nombre enter | `0` | Els fitxers de proves que s'executen alhora. `0` vol dir un per nucli. |

## `[tasks]`

Els treballs del projecte, que executa `luna task`. Cada tasca és una taula amb el nom de la seva clau: `[tasks.gen]`. Vegeu [Executa les tasques d'un projecte](../guides/project-tasks.md).

| Clau | Tipus | Per defecte | Significat |
|---|---|---|---|
| `desc` | cadena | cap | Una línia que `luna task` mostra a la seva llista. |
| `script` | ruta | cap | Un fitxer Lua, que s'executa com `luna run <fitxer>` des de l'arrel del projecte. |
| `luna` | matriu de cadenes | cap | Els arguments del mateix luna: `["test", "--filter", "fs"]` executa `luna test --filter fs`. No pot ser buit. |
| `depends` | matriu de noms | cap | Les tasques que s'executen abans d'aquesta, en l'ordre escrit. |
| `env` | taula de cadenes | cap | Variables que s'afegeixen a l'entorn de la tasca. |

```toml
[tasks.check]
desc = "Tot el que cal executar abans d'un commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

- Un nom compleix `[a-z0-9][a-z0-9_:-]*` i té com a màxim 64 caràcters.
- Una tasca té com a màxim una de les claus `script` i `luna`. Una tasca sense cap és un grup i necessita `depends`.
- Cada nom de `depends` és una tasca, i cap cadena de `depends` torna a la seva pròpia tasca.
- La ruta de `script` és relativa al projecte i segueix les regles de les rutes de dalt. El fitxer pot faltar quan es carrega `Luna.toml`: `luna task` el comprova quan la tasca està a punt d'executar-se.
- Luna comprova `[tasks]` cada vegada que carrega `Luna.toml`, per a qualsevol ordre.

## `[dependencies]`

Les biblioteques que fa servir el projecte (vegeu [Fer servir biblioteques d'altres](../guides/dependencies.md)). Una clau és el nom d'una dependència: `<host>/<ruta>`, la ruta d'un repositori git. Un valor és una cadena de requisit, o una taula amb exactament una de `version` i `commit`. luna add escriu aquesta taula, ordenada, i conserva els comentaris de les seves línies; la resta del fitxer queda com està. `Luna.lock` fixa els fitxers exactes.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Un requisit git `v1.2.0` vol dir `>= 1.2.0, < 2.0.0` (`0.x`: per sota de la menor següent). Un nom incorrecte és `E1201`, un valor incorrecte `E0603`.

## `[lint]`

Configuració de `luna lint`, i de les comprovacions que `luna build`, `luna run` i `luna test` hi fan.

| Clau | Tipus | Per defecte | Significat |
|---|---|---|---|
| `enabled` | booleà | `true` | `false` desactiva les comprovacions que `luna build`, `luna run` i `luna test` fan. `luna lint` continua executant-se. |
| `exclude` | matriu de cadenes | `[]` | Patrons glob dels fitxers que el linter omet. |
| `globals` | matriu de cadenes | `[]` | Noms globals que es consideren definits, per exemple `"love"`. |
| `levels` | taula | `{}` | El nivell de cada lint, per codi, per nom o per grup. Vegeu més avall. |

Els nivells són `"allow"`, `"warn"` o `"deny"`. Un grup és un de `correctness`, `suspicious`, `style`, `complexity`, `perf`, `pedantic`, `annotations` i `doc`. Un codi o un nom és un sol lint, per exemple `L3005` o `redundant-return`:

```toml
[lint.levels]
pedantic = "warn"
L3005 = "allow"
```

La línia de comandes canvia aquests nivells per a una sola execució: `-W`, `-A` i `-D` a [Revisar el codi](../guides/lint.md).

## `[fmt]`

Configuració de `luna fmt`. Cada clau és una opció del formatador, pel seu nom. El valor per defecte és l'estil de luna: dos espais, línies de 120 columnes i cometes dobles. `exclude` és una matriu de patrons glob dels fitxers que `luna fmt` omet. `sort_requires` (`true` o `false`, per defecte `true`) ordena el bloc inicial de línies `local x = require("module")` per mòdul.

| Opció | Valors | Per defecte |
|---|---|---|
| `indent_style` | `space`, `tab` | `space` |
| `indent_size` | un nombre enter, de 1 a 10000 | `2` |
| `tab_width` | un nombre enter, de 1 a 10000 | `2` |
| `continuation_indent` | un nombre enter, de 1 a 10000 | `2` |
| `max_line_length` | un nombre enter, de 1 a 10000 | `120` |
| `quote_style` | `double`, `single`, `none` | `double` |
| `end_of_line` | `lf`, `crlf`, `cr`, `auto` | `lf` |
| `detect_end_of_line` | `true`, `false` | `false` |
| `insert_final_newline` | `true`, `false` | `true` |
| `table_separator_style` | `comma`, `semicolon` | `comma` |
| `trailing_table_separator` | `always`, `never`, `smart`, `keep` | `smart` |
| `call_arg_parentheses` | `always`, `keep`, `remove`, `remove_string_only`, `remove_table_only` | `always` |
| `break_table_list` | `smart`, `never`, `lazy` | `smart` |
| `remove_call_expression_list_finish_comma` | `true`, `false` | `true` |
| `space_around_table_field_list` | `true`, `false` | `true` |
| `space_before_function_open_parenthesis` | `true`, `false` | `false` |
| `space_before_function_call_open_parenthesis` | `true`, `false` | `false` |
| `space_before_closure_open_parenthesis` | `true`, `false` | `false` |
| `space_inside_function_call_parentheses` | `true`, `false` | `false` |
| `space_inside_function_param_list_parentheses` | `true`, `false` | `false` |
| `space_inside_square_brackets` | `true`, `false` | `false` |
| `space_around_table_append_operator` | `true`, `false` | `false` |
| `space_around_math_operator` | `true`, `false`, `no_space_asym` | `true` |
| `space_around_concat_operator` | `always`, `none`, `no_space_asym` | `always` |
| `space_around_logical_operator` | `true`, `false` | `true` |
| `space_after_comma` | `true`, `false` | `true` |
| `space_after_comma_in_for_statement` | `true`, `false` | `true` |
| `space_before_inline_comment` | `keep` o un nombre d'espais | `1` |
| `space_after_comment_dash` | `true`, `false` | `false` |
| `align_continuous_assign_statement` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_rect_table_field` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_inline_comment` | `true`, `false` | `false` |
| `align_function_params` | `true`, `false` | `false` |
| `align_call_args` | `true`, `false` | `false` |
| `align_array_table` | `true`, `false`, `contain_curly` | `false` |
| `align_if_branch` | `true`, `false` | `false` |
| `line_space_after_function_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `fixed(2)` |
| `line_space_around_block` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `fixed(1)` |
| `line_space_after_local_or_assign_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_if_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_for_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_while_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_do_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_repeat_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_expression_statement` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `line_space_after_comment` | `keep`, `fixed(N)`, `min(N)` o `max(N)` | `max(2)` |
| `end_statement_with_semicolon` | `keep`, `always`, `never`, `replace_with_newline`, `same_line` | `never` |
| `remove_leading_zero_in_float` | `true`, `false` | `false` |
| `keep_indents_on_empty_lines` | `true`, `false` | `false` |
| `auto_collapse_lines` | `true`, `false` | `false` |

Per exemple, per usar tabuladors i 100 columnes:

```toml
[fmt]
indent_style = "tab"
max_line_length = 100
```

Vegeu [Formatar el codi](../guides/format.md) per saber com s'apliquen les opcions.

## `[doc]`

Configuració de `luna doc`: el lloc que compila i on enllacen els seus noms.

| Clau | Tipus | Per defecte | Significat |
|---|---|---|---|
| `output` | ruta | `dist/doc` | El directori del lloc. |
| `title` | cadena | el nom del paquet | El títol del lloc. |
| `logo` | ruta | cap | Una imatge a la barra superior. També és la icona, tret que `favicon` estigui definit. |
| `favicon` | ruta | cap | La icona del lloc. |
| `accent` | `#rrggbb` | cap | El color d'èmfasi. Els colors clars i foscos es deriven d'ell. |
| `theme` | taula | cap | Els colors del lloc, per nom: vegeu [`[doc.theme]`](#doctheme). |
| `css` | ruta | cap | Un full d'estils afegit després del de luna. |
| `fonts` | `luna` o `system` | `luna` | Les tipografies del lloc. |
| `guides` | ruta | `docs` | El directori de les pàgines de guia. |
| `source` | cadena | cap | Una URL amb `{path}` i `{line}` per als enllaços «source». |
| `std_url` | cadena | cap | On enllacen els noms de @std. |
| `language` | `en`, `es`, `pt`, `fr`, `it`, `ro` o `ca` | `en` | L'idioma de la interfície del lloc i de les guies. Les traduccions de les guies (`name.es.md`) es compilen sota `es/`: vegeu [Traduir les guies](../guides/document.md#tradueix-les-guies). També és l'idioma dels títols que `luna doc` afegeix al terminal i en Markdown (`## Funcions`). |
| `exclude` | matriu de cadenes | `[]` | Els mòduls que el lloc deixa fora. |
| `private` | booleà | `false` | `true` documenta també els elements privats. |
| `links` | taula de URL | `{}` | Els llocs d'altres projectes, per nom: `links = { penlight = "https://example.com/penlight/" }`. |
| `examples` | matriu de rutes | `["examples", "tests"]` | On troba `luna doc` les crides de cada funció. |

Vegeu [Documentar el codi](../guides/document.md).

### `[doc.theme]`

Els colors del lloc. `[doc.theme]` defineix el tema clar i `[doc.theme.dark]` el fosc. Cada valor és un color com `#rgb`, `#rrggbb` o `#rrggbbaa`. Un nom que es deixa fora manté el color de luna:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"
text = "#333333"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
text = "#f8f8f2"
keyword = "#bd93f9"
string = "#f1fa8c"
```

| Nom | Què acoloreix |
|---|---|
| `background` | La pàgina. |
| `text` | El text. |
| `muted` | El text secundari: les pàgines de la barra lateral, les etiquetes. |
| `border` | Les línies i les vores de les caixes. |
| `accent` | Els títols i les signatures. |
| `accent_hover` | L'èmfasi sota el punter. |
| `link` | Tots els enllaços, i la pàgina actual de la barra lateral. |
| `link_hover` | Un enllaç sota el punter. |
| `sidebar` | La barra lateral. |
| `sidebar_hover` | Una pàgina de la barra lateral sota el punter. |
| `card` | Les caixes de funcions i de taules. |
| `code` | Els blocs de codi. |
| `inline_code` | El codi dins d'una frase. |
| `scrollbar` | Les barres de desplaçament. |
| `keyword` | Les paraules clau del codi (`local`, `function`, `if`). |
| `string` | Les cadenes del codi. |
| `comment` | Els comentaris del codi. |
| `number` | Els nombres, `true`, `false` i `nil` al codi. |
| `function` | Els noms de funció al codi, les comandes del codi de shell i les claus de TOML. |
| `type` | Els tipus a les signatures i al codi. |
| `operator` | Els operadors del codi. |
| `annotation` | Les etiquetes `---@` als comentaris de Lua. |

El canvi del lector entre clar i fosc continua funcionant: tria un dels dos temes.

## Errors a Luna.toml

Luna revisa tot el fitxer abans d'executar una comanda. Cada problema és un error amb un codi:

| Codi | Problema | Exemple de missatge |
|---|---|---|
| `E0601` | El fitxer no és TOML vàlid. | `error[E0601]: missing right-bracket` |
| `E0602` | Una taula o una clau és desconeguda. | `error[E0602]: Luna.toml: build.foo: unknown key` |
| `E0603` | Un valor té el tipus equivocat o està fora de rang. | `error[E0603]: Luna.toml: build.optimize: must be speed, size or debug` |
| `E0604` | El nom del paquet no coincideix amb el patró. | `error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)` |
| `E0605` | La versió no és `MAJOR.MINOR.PATCH`. | `error[E0605]: Luna.toml: package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)` |
| `E0606` | Una ruta surt del projecte o no és neta. | `error[E0606]: Luna.toml: build.entry: must be a relative path inside the project, without . or .. components` |
| `E1002` | Les tasques depenen les unes de les altres en cercle. | `error[E1002]: Luna.toml: tasks.a.depends: dependency cycle: a → b → a` |
| `E1003` | `depends` anomena una tasca que no existeix. | `error[E1003]: Luna.toml: tasks.check.depends: tset is not a task` |
| `E1005` | Una tasca té `script` i `luna` alhora. | `error[E1005]: Luna.toml: tasks.r: script and luna cannot both be set` |
| `E1006` | Una tasca no té res a executar ni `depends`. | `error[E1006]: Luna.toml: tasks.check: has nothing to run: set script, luna or depends` |
| `E1008` | El nom d'una tasca no compleix el patró. | `error[E1008]: Luna.toml: tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)` |

Els missatges de dalt estan copiats de les execucions de luna. Una taula `[package]` que falta dona `error[E0603]: Luna.toml: package: required table`.

## Vegeu també

- [La comanda luna](cli.md): les opcions que substitueixen aquesta configuració.
- [Variables d'entorn](environment.md): la configuració que no pertany a un projecte.

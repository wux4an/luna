---
title: Luna.toml
order: 20
---

# Luna.toml

`Luna.toml` marque un projet. Luna le lit dans le dossier le plus proche qui en contient un, d'abord le dossier courant, puis chaque dossier parent. Le fichier a sept tables : `[package]`, `[build]`, `[test]`, `[tasks]`, `[lint]`, `[fmt]` et `[doc]`. Chaque table et chaque clé sont facultatives, sauf `[package]`, son `name` et sa `version`. Les tables et les clés inconnues sont des erreurs.

Un fichier complet avec les valeurs par défaut écrites :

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

Le paquet est obligatoire. Son nom est celui du projet et du binaire.

| Clé | Type | Par défaut | Signification |
|---|---|---|---|
| `name` | chaîne | obligatoire | Le nom du paquet : `[a-z][a-z0-9_-]*`, au plus 64 caractères. |
| `version` | chaîne | obligatoire | `MAJOR.MINOR.PATCH`, comme `0.1.0`, avec un suffixe `-` ou `+` facultatif. |
| `description` | chaîne | aucun | Une phrase sur le projet. |
| `modules` | chaîne | `"src"` | Où sont les modules d'un projet bibliothèque, pour les projets qui en dépendent. |

## `[build]`

Réglages de `luna build` en mode projet. Les options de `luna build` les remplacent.

| Clé | Type | Par défaut | Signification |
|---|---|---|---|
| `entry` | chemin ou `false` | `src/main.lua` | Le script d'entrée du programme. `false` signifie qu'il n'y a pas de programme : seul le script de compilation s'exécute. |
| `output` | chemin | `dist` | Le dossier des binaires. |
| `optimize` | `speed`, `size` ou `debug` | `speed` | Ce que le binaire optimise. Voir [Cibles et modes d'optimisation](targets.md). |
| `targets` | liste de chaînes | `[]` | Les cibles pour lesquelles compiler, comme `"linux/arm64"`. Une liste vide désigne cette machine. |
| `script` | chemin ou `false` | `build.lua` | Le script de compilation, exécuté avant la compilation. `false` n'en exécute aucun. Voir [Exécuter du code avant la compilation](../guides/build-script.md). |
| `allow` | liste de chaînes | `[]` | Permissions que le script a sans demander : `net`, `run:<nom>`, `env:<NOM>` et `read:<chemin>`. |

Un chemin est relatif au projet et ne peut pas contenir de composants `.` ou `..`.

## `[test]`

Réglages de `luna test`.

| Clé | Type | Par défaut | Signification |
|---|---|---|---|
| `paths` | liste de chemins | `["tests", "src"]` | Où `luna test` cherche les fichiers de test. |
| `timeout` | nombre entier de secondes | `60` | La limite de temps de chaque fichier de test. `0` signifie sans limite. |
| `jobs` | nombre entier | `0` | Les fichiers de test qui tournent en même temps. `0` signifie un par cœur. |

## `[tasks]`

Les travaux du projet, lancés par `luna task`. Chaque tâche est une table nommée par sa clé : `[tasks.gen]`. Voir [Lancer les tâches d'un projet](../guides/project-tasks.md).

| Clé | Type | Par défaut | Signification |
|---|---|---|---|
| `desc` | chaîne | aucun | Une ligne que `luna task` montre dans sa liste. |
| `script` | chemin | aucun | Un fichier Lua, lancé comme `luna run <fichier>` depuis la racine du projet. |
| `luna` | liste de chaînes | aucun | Les arguments de luna lui-même : `["test", "--filter", "fs"]` lance `luna test --filter fs`. Il ne peut pas être vide. |
| `depends` | liste de noms | aucun | Les tâches qui s'exécutent avant celle-ci, dans l'ordre écrit. |
| `env` | table de chaînes | aucun | Des variables ajoutées à l'environnement de la tâche. |

```toml
[tasks.check]
desc = "Tout ce qu'il faut lancer avant un commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

- Un nom respecte `[a-z0-9][a-z0-9_:-]*` et a au plus 64 caractères.
- Une tâche a au plus une des clés `script` et `luna`. Une tâche sans aucune est un groupe et a besoin de `depends`.
- Chaque nom de `depends` est une tâche, et aucune chaîne de `depends` ne revient à sa propre tâche.
- Le chemin de `script` est relatif au projet et suit les règles des chemins ci-dessus. Le fichier peut manquer au chargement de `Luna.toml` : `luna task` le vérifie quand la tâche va s'exécuter.
- Luna vérifie `[tasks]` à chaque chargement de `Luna.toml`, pour chaque commande.

## `[dependencies]`

Les bibliothèques que le projet utilise (voir [Utiliser les bibliothèques des autres](../guides/dependencies.md)). Une clé est le nom d'une dépendance : `<hôte>/<chemin>`, le chemin d'un dépôt git. Une valeur est une chaîne d'exigence, ou une table avec exactement une de `version` et `commit`. luna add écrit cette table, triée, et garde les commentaires de ses lignes ; le reste du fichier reste tel quel. `Luna.lock` fixe les fichiers exacts.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Une exigence git `v1.2.0` signifie `>= 1.2.0, < 2.0.0` (`0.x` : sous la mineure suivante). Un nom incorrect est `E1201`, une valeur incorrecte `E0603`.

## `[lint]`

Réglages de `luna lint`, et des contrôles que `luna build`, `luna run` et `luna test` font avec lui.

| Clé | Type | Par défaut | Signification |
|---|---|---|---|
| `enabled` | booléen | `true` | `false` désactive les contrôles que `luna build`, `luna run` et `luna test` font. `luna lint` tourne toujours. |
| `exclude` | liste de chaînes | `[]` | Motifs glob des fichiers que le linter ignore. |
| `globals` | liste de chaînes | `[]` | Noms globaux définis, par exemple `"love"`. |
| `levels` | table | `{}` | Le niveau de chaque lint, par code, par nom ou par groupe. Voir ci-dessous. |

Les niveaux sont `"allow"`, `"warn"` ou `"deny"`. Un groupe est l'un de `correctness`, `suspicious`, `style`, `complexity`, `perf`, `pedantic`, `annotations` et `doc`. Un code ou un nom désigne un seul lint, par exemple `L3005` ou `redundant-return` :

```toml
[lint.levels]
pedantic = "warn"
L3005 = "allow"
```

La ligne de commande change ces niveaux pour une seule exécution : `-W`, `-A` et `-D` dans [Vérifier votre code](../guides/lint.md).

## `[fmt]`

Réglages de `luna fmt`. Chaque clé est une option du formateur, avec son nom. La valeur par défaut est le style de luna : deux espaces, des lignes de 120 colonnes et des guillemets doubles. `exclude` est une liste de motifs glob des fichiers que `luna fmt` ignore. `sort_requires` (`true` ou `false`, par défaut `true`) trie le bloc du début de `local x = require("module")` par module.

| Option | Valeurs | Par défaut |
|---|---|---|
| `indent_style` | `space`, `tab` | `space` |
| `indent_size` | un nombre entier, de 1 à 10000 | `2` |
| `tab_width` | un nombre entier, de 1 à 10000 | `2` |
| `continuation_indent` | un nombre entier, de 1 à 10000 | `2` |
| `max_line_length` | un nombre entier, de 1 à 10000 | `120` |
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
| `space_before_inline_comment` | `keep` ou un nombre d'espaces | `1` |
| `space_after_comment_dash` | `true`, `false` | `false` |
| `align_continuous_assign_statement` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_rect_table_field` | `true`, `false`, `when_extra_space` | `false` |
| `align_continuous_inline_comment` | `true`, `false` | `false` |
| `align_function_params` | `true`, `false` | `false` |
| `align_call_args` | `true`, `false` | `false` |
| `align_array_table` | `true`, `false`, `contain_curly` | `false` |
| `align_if_branch` | `true`, `false` | `false` |
| `line_space_after_function_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `fixed(2)` |
| `line_space_around_block` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `fixed(1)` |
| `line_space_after_local_or_assign_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_if_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_for_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_while_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_do_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_repeat_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_expression_statement` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `line_space_after_comment` | `keep`, `fixed(N)`, `min(N)` ou `max(N)` | `max(2)` |
| `end_statement_with_semicolon` | `keep`, `always`, `never`, `replace_with_newline`, `same_line` | `never` |
| `remove_leading_zero_in_float` | `true`, `false` | `false` |
| `keep_indents_on_empty_lines` | `true`, `false` | `false` |
| `auto_collapse_lines` | `true`, `false` | `false` |

Par exemple, pour utiliser des tabulations et 100 colonnes :

```toml
[fmt]
indent_style = "tab"
max_line_length = 100
```

Voir [Formater votre code](../guides/format.md) pour savoir comment les options s'appliquent.

## `[doc]`

Réglages de `luna doc` : le site qu'il compile et l'endroit où ses noms renvoient.

| Clé | Type | Par défaut | Signification |
|---|---|---|---|
| `output` | chemin | `dist/doc` | Le dossier du site. |
| `title` | chaîne | le nom du paquet | Le titre du site. |
| `logo` | chemin | aucun | Une image dans la barre du haut. C'est aussi l'icône, sauf si `favicon` est défini. |
| `favicon` | chemin | aucun | L'icône du site. |
| `accent` | `#rrggbb` | aucun | La couleur d'accent. Les couleurs claires et sombres en découlent. |
| `theme` | table | aucun | Les couleurs du site, par nom : voir [`[doc.theme]`](#doctheme). |
| `css` | chemin | aucun | Une feuille de style ajoutée après celle de luna. |
| `fonts` | `luna` ou `system` | `luna` | Les polices du site. |
| `guides` | chemin | `docs` | Le dossier des pages de guides. |
| `source` | chaîne | aucun | Une URL avec `{path}` et `{line}` pour les liens « source ». |
| `std_url` | chaîne | aucun | Où les noms de @std renvoient. |
| `language` | `en`, `es`, `pt`, `fr`, `it`, `ro` ou `ca` | `en` | La langue de l'interface du site et des guides. Les traductions des guides (`name.es.md`) se compilent sous `es/` : voir [Traduire les guides](../guides/document.md#traduire-les-guides). C'est aussi la langue des titres que `luna doc` ajoute dans le terminal et en Markdown (`## Fonctions`). |
| `exclude` | liste de chaînes | `[]` | Modules que le site laisse de côté. |
| `private` | booléen | `false` | `true` documente aussi les éléments privés. |
| `links` | table d'URL | `{}` | Les sites d'autres projets, par nom : `links = { penlight = "https://example.com/penlight/" }`. |
| `examples` | liste de chemins | `["examples", "tests"]` | Où `luna doc` trouve les appels de chaque fonction. |

Voir [Documenter votre code](../guides/document.md).

### `[doc.theme]`

Les couleurs du site. `[doc.theme]` règle le thème clair et `[doc.theme.dark]` le thème sombre. Chaque valeur est une couleur sous forme `#rgb`, `#rrggbb` ou `#rrggbbaa`. Un nom absent garde la couleur de luna :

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

| Nom | Ce qu'il colore |
|---|---|
| `background` | La page. |
| `text` | Le texte. |
| `muted` | Le texte secondaire : les pages de la barre latérale, les étiquettes. |
| `border` | Les lignes et les bords des encadrés. |
| `accent` | Les titres et les signatures. |
| `accent_hover` | L'accent sous le pointeur. |
| `link` | Chaque lien, et la page courante de la barre latérale. |
| `link_hover` | Un lien sous le pointeur. |
| `sidebar` | La barre latérale. |
| `sidebar_hover` | Une page de la barre latérale sous le pointeur. |
| `card` | Les encadrés des fonctions et des tables. |
| `code` | Les blocs de code. |
| `inline_code` | Le code dans une phrase. |
| `scrollbar` | Les barres de défilement. |
| `keyword` | Les mots-clés du code (`local`, `function`, `if`). |
| `string` | Les chaînes du code. |
| `comment` | Les commentaires du code. |
| `number` | Les nombres, `true`, `false` et `nil` dans le code. |
| `function` | Les noms de fonctions dans le code, les commandes dans le code shell, les clés en TOML. |
| `type` | Les types dans les signatures et le code. |
| `operator` | Les opérateurs du code. |
| `annotation` | Les balises `---@` dans les commentaires Lua. |

Le sélecteur de thème clair ou sombre du lecteur continue de marcher : il choisit l'un des deux thèmes.

## Erreurs dans Luna.toml

Luna vérifie tout le fichier avant de lancer une commande. Chaque problème est une erreur avec un code :

| Code | Problème | Exemple de message |
|---|---|---|
| `E0601` | Le fichier n'est pas du TOML valide. | `error[E0601]: missing right-bracket` |
| `E0602` | Une table ou une clé est inconnue. | `error[E0602]: Luna.toml: build.foo: unknown key` |
| `E0603` | Une valeur a le mauvais type ou est hors limites. | `error[E0603]: Luna.toml: build.optimize: must be speed, size or debug` |
| `E0604` | Le nom du paquet ne correspond pas au motif. | `error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)` |
| `E0605` | La version n'est pas `MAJOR.MINOR.PATCH`. | `error[E0605]: Luna.toml: package.version: must be MAJOR.MINOR.PATCH (e.g. 0.1.0)` |
| `E0606` | Un chemin sort du projet ou n'est pas propre. | `error[E0606]: Luna.toml: build.entry: must be a relative path inside the project, without . or .. components` |
| `E1002` | Des tâches dépendent les unes des autres en cercle. | `error[E1002]: Luna.toml: tasks.a.depends: dependency cycle: a → b → a` |
| `E1003` | `depends` nomme une tâche qui n'existe pas. | `error[E1003]: Luna.toml: tasks.check.depends: tset is not a task` |
| `E1005` | Une tâche a à la fois `script` et `luna`. | `error[E1005]: Luna.toml: tasks.r: script and luna cannot both be set` |
| `E1006` | Une tâche n'a rien à lancer et pas de `depends`. | `error[E1006]: Luna.toml: tasks.check: has nothing to run: set script, luna or depends` |
| `E1008` | Le nom d'une tâche ne respecte pas le motif. | `error[E1008]: Luna.toml: tasks.Gen Docs: must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)` |

Les messages ci-dessus sont copiés de vraies exécutions de luna. Une table `[package]` absente donne `error[E0603]: Luna.toml: package: required table`.

## Voir aussi

- [La commande luna](cli.md) : les options qui remplacent ces réglages.
- [Variables d'environnement](environment.md) : les réglages qui n'ont pas leur place dans un projet.

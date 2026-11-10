---
title: Documenter votre code
order: 60
---

# Documenter votre code

`luna doc` compile un site de documentation à partir des commentaires de votre code Lua. Un commentaire au-dessus d'une fonction documente cette fonction, et chaque exemple d'un commentaire s'exécute comme un test. Ce guide montre comment écrire les commentaires, vérifier les exemples et publier le site.

## Écrire un commentaire de documentation

Un commentaire de documentation commence par `---` et se place juste au-dessus de la fonction ou de la table qu'il décrit. Sa première phrase est le résumé qui apparaît dans les listes. Les lignes `---@param` et `---@return` donnent les types des valeurs. Un exemple est un bloc `lua` dans le commentaire :

```lua no-run
local greet = {}

--- Un message de bienvenue pour `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
  return ("Hello, %s!"):format(name)
end

return greet
```

L'exemple du commentaire est un test. Il montre la valeur que la fonction renvoie, et `luna test` la vérifie.

## Lire un nom dans le terminal

Donnez un nom à `luna doc` pour afficher sa documentation dans le terminal. Pour `greet.hello`, il affiche la signature de la fonction, son résumé, ainsi que ses paramètres et ses valeurs de retour :

```sh
luna doc greet.hello
```

Un nom est cherché dans les modules du projet, puis dans `@std`. Les noms de `@std` s'écrivent avec leur préfixe, comme dans le code : `luna doc @std.fs.read`. Un nom a besoin d'un projet, c'est-à-dire un `Luna.toml` dans le dossier ou au-dessus. Hors projet, `luna doc greet.hello` s'arrête tout de suite avec l'erreur `E0715`. Les noms de `@std` fonctionnent partout.

## Documenter des fichiers

Donnez à `luna doc` le chemin d'un ou de plusieurs fichiers pour documenter ces fichiers, dans un projet ou non :

```sh
luna doc ./hello.lua
luna doc a.lua b.lua
```

Le terminal affiche chaque module des fichiers, avec chaque élément en entier. Un argument est un fichier quand il existe, ou quand il se termine par `.lua`. Un fichier `.lua` qui n'existe pas donne l'erreur `E0716`. Des fichiers et un nom ensemble donnent l'erreur `E0717`.

Les autres options fonctionnent aussi sur les fichiers. `-o dir` et `--serve` ne font un site que de ces fichiers. `--check` lance leurs exemples et vérifie leur documentation. `--coverage` et `--format` n'utilisent que ces fichiers.

```sh
luna doc ./hello.lua -o site
luna doc ./hello.lua --check
```

## Lire la documentation de luna et de @std

`luna doc @std` liste les modules de la bibliothèque standard dans le terminal, chacun avec son résumé, et `luna doc @std.fs.read` affiche un seul nom. Les deux fonctionnent partout. `@std` n'écrit jamais de site : `-o` et `--serve` avec lui s'arrêtent avec l'erreur `E0718`. `--format md|json`, `--check` et `--coverage` fonctionnent avec `@std` ; `--format` écrit sur la sortie standard.

Pour lire toute la documentation de luna, ses guides et la référence de `@std`, sous forme de site, lancez :

```sh
luna --tour
```

Il sert le site installé par la compilation de luna à côté du binaire, sur `localhost`, à partir du port 4242 (ou du suivant libre), jusqu'à ce que vous appuyiez sur Ctrl-C.

Le site d'un projet ne relie les noms de `@std` que si `[doc] std_url` indique où se trouve leur référence ; sans cela, ce sont de simples fragments de code.

## Vérifier les exemples

`luna doc --check` lance les exemples de la documentation, comme le fait `luna test`. Il n'écrit rien. Un exemple qui échoue est une erreur, avec le code `L8002` :

```sh
luna doc --check
```

```text
src/greet.lua (0.08 s)
  ✓ doc: greet.hello (block 1)

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Trouver les noms sans documentation

`luna doc --coverage` montre la part de chaque module qui a une documentation et des exemples :

```sh
luna doc --coverage
```

```text
module  documented  with examples
greet   1/2  50%    1/1 100%
messy   0/1   0%    —
typo    0/1   0%    —
total   1/4  25%    1/1 100%
```

Les lints `doc` vérifient aussi les commentaires. Par exemple, `broken-doc-link` signale un lien vers un nom qui n'existe pas. Voir [Codes d'erreur et de lint](../reference/codes.md).

## Compiler le site

Lancez `luna doc` sans nom. Il écrit le site dans `dist/doc`, qui est l'`output` de `[doc]` :

```sh
luna doc
```

```text
luna doc: 32 page(s) in dist/doc
```

Ouvrez `dist/doc/index.html` dans un navigateur. Le site est un dossier de fichiers statiques. Copiez ce dossier sur n'importe quel serveur web pour le publier.

Pour voir les changements pendant que vous modifiez, lancez `luna doc --serve`. Il sert le site sur `localhost`, le recompile à chaque modification et recharge le navigateur.

## Ajouter des guides

Chaque fichier Markdown de `docs` est une page du site. Un guide commence par un en-tête qui donne son titre et sa place dans la barre latérale :

```md
---
title: Your first project
order: 30
---
```

Le dossier `docs` est celui par défaut. Réglez `guides` dans `[doc]` pour utiliser un autre dossier. Pour relier un élément du code, mettez son nom entre crochets et en police de code, comme ``[`greet.hello`]``.

## Traduire les guides

Écrivez une traduction sous forme de fichier Markdown à côté de l'original. Ajoutez le code de langue au nom, avant `.md` : `docs/start/hello.md` en espagnol devient `docs/start/hello.es.md`, et l'accueil `docs/index.md` devient `docs/index.es.md`. Rien n'est à configurer.

```text
docs/
  index.md
  index.es.md
  start/
    hello.md
    hello.es.md
```

Les langues sont les valeurs que `language` prend dans `[doc]` : `en`, `es`, `pt`, `fr`, `it`, `ro` et `ca`. Un nom comme `v1.2.md` est un guide ordinaire, car `2` n'est pas une langue.

`luna doc` compile le site une fois pour chaque langue qu'il trouve. La langue des guides (`language`, `en` par défaut) est à la racine du site. Chaque autre langue a son propre dossier : `es/index.html`, `es/guide.start.hello.html`, `es/std.fs.html`. Dans chaque langue :

- Le texte du site (Chercher, Paramètres, Renvoie) est dans cette langue.
- Un guide est sa traduction quand elle existe. Sinon, c'est l'original, avec une note qui indique qu'il n'est pas encore traduit.
- Les pages des modules et des types sont les mêmes. Les commentaires de documentation ne sont pas traduits.
- Chaque guide a le titre et le `order` de son propre en-tête.
- Un lien vers un autre guide, comme `[next](next.md)`, mène à la page de la même langue.
- La recherche, l'index et les copies Markdown sont ceux de cette langue.

Quand le site a plusieurs langues, la barre du haut a un menu pour changer de langue. Chaque entrée est un lien vers la même page.

Une traduction est un guide, et son code peut différer de celui de l'original. `luna test` et `luna doc --check` lancent ses exemples comme des tests propres, et vérifient ses blocs `no-run`.

Une traduction a besoin de son original. Si `docs/start/hello.md` n'existe pas, `docs/start/hello.es.md` est une erreur, `E0714`, qui nomme le fichier. Une traduction dans la langue des guides est aussi une erreur.

## Régler les paramètres du site

La table `[doc]` de `Luna.toml` règle le titre, le logo, la couleur d'accent et les liens vers les fichiers source. Voir [Luna.toml](../reference/toml.md).

## Changer les couleurs

Réglez les couleurs du site dans `[doc.theme]`, et celles de son thème sombre dans `[doc.theme.dark]`. Chaque nom est facultatif :

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
keyword = "#bd93f9"
```

Recompilez le site pour voir ces couleurs. Chaque nom que le thème accepte est dans [`[doc.theme]`](../reference/toml.md#doctheme).

## Ce qui peut mal tourner

- Un exemple qui échoue arrête `luna doc --check` avec le code de sortie `1`. Lisez le message : il nomme la ligne du commentaire.
- Une traduction sans son original arrête `luna doc`, `luna doc --check` et `luna test` avec `E0714`. Écrivez l'original, ou renommez le fichier.
- Un nom privé, comme `_helper` ou un nom marqué `---@private`, est laissé de côté du site. Utilisez `--private` pour l'inclure.

## Voir aussi

- [Organiser et filtrer les tests](tests.md) : les tests que `luna test` lance, avec les exemples.
- [Configurer un projet](config.md) : les réglages `[doc]` de `Luna.toml`.

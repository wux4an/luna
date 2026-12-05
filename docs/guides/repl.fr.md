---
title: Essayer du code dans le REPL
order: 5
---

# Essayer du code dans le REPL

Le REPL est l'endroit où vous tapez du Lua et voyez ses résultats aussitôt. Servez-vous-en pour essayer une idée, explorer une fonction de [`@std.fs`] ou charger les modules de votre projet et les appeler. `luna -e` et `luna -` exécutent du code qui n'est pas dans un fichier.

## Le lancer

Lancez `luna repl`. Lancer `luna` seul, dans un terminal, revient au même.

```sh
luna repl
```

Dans un terminal en couleurs, luna vous accueille avec une plaque, et la lune du jour est dans son cadre. Un terminal étroit, ou sans couleurs, reçoit une seule ligne. `luna repl -q` démarre sans accueil et se termine sans adieu.

```text
> 1 + 1
2
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   Lit un fichier entier et renvoie son contenu en octets.
```

## Taper du code

- **Une expression montre sa valeur.** `x = 1` n'affiche rien et `x` affiche `1`. Plusieurs valeurs sont séparées par des tabulations, comme le fait `print`.
- **Une instruction inachevée continue sur la ligne suivante.** L'invite `…` est indentée selon les blocs ouverts. Appuyez sur `Alt-Entrée` pour ajouter une ligne à une saisie déjà complète. Une ligne vide après une saisie ouverte l'exécute, et l'erreur s'affiche.
- **Un `local` de niveau supérieur survit.** `local fs = require("@std.fs")` sur une ligne, `fs.read` sur la suivante. Il diffère de Lua sur un point : un nom déclaré de nouveau (`local x = 1`, puis `local x = 2`) est une seule variable, donc une fonction qui a utilisé le premier `x` voit le second.
- **`_` garde le dernier résultat.** `_1`, `_2` et les suivants gardent chacune de ses valeurs.
- **Une liste d'enregistrements est un tableau** quand elle tient dans le terminal.
- **Une erreur s'affiche comme luna affiche toutes les erreurs**, avec son code et la trace de votre code seulement. La session continue.

Ctrl-C efface la saisie ; sur une saisie vide, il quitte le REPL, comme Ctrl-D. Pendant qu'un code s'exécute, il l'arrête et affiche `interrupted` ; ce qui s'est exécuté avant reste. Un code bloqué dans une seule fonction C n'atteint jamais un point où luna peut l'arrêter : appuyez deux fois sur Ctrl-C en une seconde et le REPL se termine.

## Touches

| Touche | Effet |
|---|---|
| Flèches, `Ctrl-A` / `Ctrl-E`, `Alt-B` / `Alt-F` | déplacer par caractère, au début et à la fin de la ligne, par mot |
| `Ctrl-W`, `Ctrl-U`, `Ctrl-K`, `Ctrl-Y` | couper un mot, jusqu'au début, jusqu'à la fin, et coller |
| `Haut`, `Bas` | parcourir l'historique selon ce que vous avez tapé |
| `Ctrl-R` | chercher dans l'historique |
| `Tab` | compléter un nom |
| `Ctrl-L` | effacer l'écran |
| `Ctrl-C` | efface la saisie ; sur une saisie vide, quitte |
| `Ctrl-D` | quitter, sur une saisie vide |

L'historique est gardé dans `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), lisible par vous seul. Une saisie qui commence par une espace n'est pas gardée.

## Compléter les noms

`Tab` complète ce qui existe vraiment : les noms de votre session, les champs d'une valeur (`string.fo` devient `string.format`) et, dans `require("…")`, les modules de [`@std`] et de votre projet. luna lit les noms sans appeler aucune de vos fonctions.

Un candidat est inséré. S'il y en a plusieurs, luna insère ce qu'ils ont en commun et montre un menu sous la ligne. `Tab` et les flèches s'y déplacent, `Entrée` prend le nom et `Échap` le ferme. Le menu dit ce qu'est le nom sélectionné et, quand luna le sait, son résumé.

Dans un appel d'une fonction documentée, un indice atténué après la ligne montre sa signature : `fs.read(` montre `@std.fs.read(path)`. La documentation se construit en arrière-plan la première fois qu'on la demande, donc l'invite n'attend jamais.

## Commandes

Une ligne qui commence par `:` est une commande du REPL.

| Commande | Effet |
|---|---|
| `:help` | les touches et les commandes |
| `:doc <nom>` | la documentation d'un nom, comme `luna doc` la montre : `:doc @std.fs.read`, `:doc greet.hello`, `:doc fs.read` |
| `:load <fichier>` | exécute un fichier dans la session : ses globales deviennent celles de la session, ses locales restent les siennes |
| `:reload [module]` | oublie un module, ou tous ceux du projet qui sont chargés, pour que le prochain `require` l'exécute de nouveau |
| `:reset` | repart avec une session neuve |
| `:clear` | efface l'écran |
| `:quit` | quitte |

## Tâches

Une tâche que [`@std.async`] a lancée continue de tourner pendant que vous tapez, et ce qu'elle affiche apparaît au-dessus de l'invite. Une expression dont la valeur est une tâche est attendue, et ses résultats sont affichés :

```text
> local async = require("@std.async")
> async.spawn(function() async.sleep(1) return 42 end)
42
```

Affectez la tâche pour la garder sans attendre : `t = async.spawn(…)`.

## Dans un projet

Lancé dans un projet (un répertoire avec un `Luna.toml`, ou en dessous), le REPL trouve les modules comme le fait `luna run` : le répertoire de l'entrée, son `lib/`, les bibliothèques de `Luna.lock` et les modules que `build.lua` génère. L'entrée elle-même n'est pas exécutée.

```sh
cd my-project
luna repl
```

```text
> local greet = require("greet")
> greet.hello("Luna")
"Hello, Luna!"
```

Après avoir changé un fichier, `:reload` l'exécute de nouveau au prochain `require`. Un projet qui construit des modules C avec `build.lua` reçoit un avertissement : luna ne charge aucun objet partagé, donc ces modules ne peuvent pas être requis dans le REPL. Exécutez le code dans un programme qui les lie, avec `luna run` ou `luna test`.

## Sur un tube

Quand son entrée n'est pas un terminal, `luna repl` lit une saisie à la fois et écrit les résultats sans couleurs, sans édition et sans invite. C'est ainsi que les scripts et les agents s'en servent :

```sh
printf 'local fs = require("@std.fs")\nfs.is_dir(".")\n' | luna repl
```

```text
true
```

Il se termine avec le statut 0, ou 1 si la dernière saisie a échoué.

Une première ligne qui commence par `#!` est ignorée. Une expression dont la valeur est une tâche est attendue, et une tâche qui ne finit jamais laisse la session en attente : affectez-la (`t = async.spawn(…)`) pour la laisser tourner, ou donnez à chaque saisie une limite de temps avec `luna repl --timeout 5`. Ce qu'une saisie affiche est écrit avant la lecture de la suivante.

## Exécuter du code sans fichier

`luna -e` exécute le code qui le suit, comme le `-c` de Python. Les arguments suivants sont dans `arg` et `...` :

```sh
luna -e 'print(1 + 1)'
luna -e 'print(...)' one two
```

`luna -` exécute le programme qu'il lit sur l'entrée standard :

```sh
echo 'print("from a pipe")' | luna -
```

`luna run -` fait de même et accepte les options de `luna run`.

Les deux s'exécutent comme `luna run` exécute un fichier : les mêmes modules, les mêmes codes de sortie, et les tâches de [`@std.async`] sont attendues à la fin. Ils n'exécutent pas `build.lua`.

## Exécuter du code dans une boîte

Le REPL exécute votre code dans une boîte de [`@std.sandbox`], et vos programmes peuvent faire de même. Une boîte est un état Lua à part, avec ses globales, ses modules et sa mémoire, et elle peut être limitée en temps et en instructions :

```lua
local sandbox = require("@std.sandbox")
local box = assert(sandbox.new({ std = { "json" } }))
local run = assert(box:load("return 1 + 1"))
run() --> 2
box:close()
```

Une limite est vérifiée entre les instructions. Un seul long appel d'une fonction C, comme un motif Lua qui revient en arrière sans fin, n'est atteint qu'à son retour.

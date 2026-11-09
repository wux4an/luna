---
title: Codes d'erreur
order: 50
---

# Codes d'erreur

Chaque message affiché par luna a un code, comme `E0201`. Le code désigne le type de problème, et il reste le même d'une version à l'autre. Cherchez un code avec `luna --explain`. La commande affiche ce que signifie le code, un exemple et la correction :

```sh
luna --explain E0201
```

```text
E0201 call-nil: a call of a variable that holds nil
```

Le code a aussi un nom, ici `call-nil`. `luna --explain` accepte l'un ou l'autre.

## Trois types de codes

- **E** désigne une erreur. Luna s'arrête, et le programme ne s'exécute pas ou ne se termine pas. `E0102` est une erreur de syntaxe. `E0204` est un appel d'un champ qui contient `nil`.
- **W** désigne un avertissement que luna émet de lui-même, par exemple sur les lints d'un programme au moment de la construction. `W0401` en fait partie.
- **L** désigne un lint. Les lints viennent de `luna lint`, qui vérifie votre code avant son exécution. Chaque lint appartient à un groupe, et le groupe fixe le niveau par défaut.

Les codes E sont regroupés par partie de luna. `E00` couvre les fichiers et les processus. `E01` couvre la syntaxe Lua. `E02` couvre les erreurs d'exécution. `E03` couvre les modules, `E04` `luna build`, `E05` `@std.embed`, `E06` les projets, `E07` la ligne de commande, `E08` `luna test` et `E09` `luna fmt`.

## Groupes et niveaux de lints

Les groupes de lints sont ceux de Clippy, et chacun a un niveau par défaut :

| Groupe | Niveau par défaut | Ce qu'il détecte |
|---|---|---|
| `correctness` | deny | Code faux. Il échoue à l'exécution, ou il ne fait pas ce qu'il annonce. |
| `suspicious` | warn | Code probablement faux. |
| `style` | warn | Code qui fonctionne mais se lit mal. |
| `complexity` | warn | Code plus compliqué que nécessaire. |
| `perf` | warn | Code qui fait plus de travail que nécessaire. |
| `pedantic` | allow | Règles strictes, désactivées par défaut. |
| `annotations` | warn | Annotations LuaLS fausses ou manquantes. |
| `doc` | warn | Problèmes de documentation, comme un lien vers un nom qui n'existe pas. |

Un niveau est `allow`, `warn` ou `deny`. `deny` fait du lint une erreur. Changez un niveau dans `[lint.levels]` de `Luna.toml`, ou sur la ligne de commande avec `-A` (allow), `-W` (warn) et `-D` (deny). La commande `luna lint -D warnings` transforme chaque avertissement en erreur, ce qui convient à une tâche d'intégration continue.

## Les erreurs arrêtent une construction

`luna build` refuse un programme qui a un lint de niveau erreur. Il nomme le lint et le code, et il ne construit rien :

```text
error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

L'option `--no-lint` construit quand même le programme. Ne l'utilisez que si vous savez que le lint ne s'applique pas.

## Pourquoi des codes

Un message avec un code peut être recherché, lié depuis la documentation et conservé stable. Le texte d'un code peut s'améliorer dans une version ultérieure, mais son sens ne change pas. Pour lister tous les codes et tous les lints, lisez la [référence des codes](../reference/codes.md). Pour lister les lints et leurs niveaux, lancez `luna lint --list`.

Voir aussi : [Votre premier programme](../start/hello.md), où vous lisez une erreur et l'expliquez.

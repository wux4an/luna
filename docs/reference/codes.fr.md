---
title: Codes d'erreur et de lint
order: 50
---

# Codes d'erreur et de lint

Chaque message que luna affiche a un code, comme `E0299` ou `L1002`. Un code garde son sens pour toujours. Un nom, comme `unchecked-result`, désigne la même chose, et luna l'accepte partout où il accepte un code.

## Les trois types

| Préfixe | Type | Signification |
|---|---|---|
| `E` | Erreur | Luna s'arrête. |
| `W` | Avertissement | Luna le signale et continue. |
| `L` | Lint | Trouvé par le linter de `luna lint`. Son niveau dit s'il est une erreur, un avertissement ou silencieux. |

Le numéro a quatre chiffres. Le premier chiffre regroupe les codes d'un domaine. Par exemple, `E0201` à `E0299` sont les erreurs d'un programme en cours d'exécution, et `L1000` à `L1054` sont les lints du groupe de correction.

## Niveaux des lints

Un lint a l'un de trois niveaux : `allow` (silencieux), `warn` (un avertissement) ou `deny` (une erreur, qui fait que `luna lint` se termine avec `1`). Chaque groupe a un niveau par défaut :

| Groupe | Niveau par défaut | Ce qu'il trouve |
|---|---|---|
| `correctness` | `deny` | Du code qui échoue ou se comporte mal à l'exécution. |
| `suspicious` | `warn` | Du code qui est probablement faux. |
| `style` | `warn` | Du code qui marche mais se lit mal. |
| `complexity` | `warn` | Du code qui peut être plus simple. |
| `perf` | `warn` | Du code lent sans raison. |
| `pedantic` | `allow` | Des contrôles stricts dont la plupart du code n'a pas besoin. |
| `annotations` | `warn` | Des erreurs dans les annotations `---@`. |
| `doc` | `warn` | Des problèmes dans les commentaires de documentation et les guides. |

Changez un niveau dans la table [`[lint.levels]`](toml.md), ou avec `-A`, `-W` et `-D` sur la ligne de commande. Voir [Configurer le linter](../guides/lint.md).

## Chercher un code

Lancez `luna --explain` avec un code ou un nom. Luna affiche ce que le code signifie, un exemple et la correction :

```sh
luna --explain E0299
```

```text
E0299 error-raised: an error the program raised itself (`error(...)`)

The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.
...

```

L'explication d'un lint fonctionne de la même façon. Avec son nom :

```sh
luna --explain unchecked-result
```

```text
L2050 unchecked-result: the `nil, message, code` of an @std function is dropped

@std functions that can fail return `nil, message, code`
(internals/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.
...
```

Pour lister chaque lint avec son groupe et son niveau par défaut, lancez `luna lint --list`. La liste complète des codes, avec un exemple et une correction pour chacun, se trouve dans `internals/errors.md` du dépôt.

## Voir aussi

- [Dépannage](../help/troubleshooting.md) : les messages que vous verrez le plus souvent, et quoi faire.
- [La commande luna](cli.md) : les options de `luna lint` et de `luna --explain`.

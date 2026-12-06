---
title: Configurer un projet
order: 70
---

# Configurer un projet

Un projet garde ses réglages dans `Luna.toml`, à sa racine. Luna lit ce fichier pour chaque commande du projet. Ce guide montre comment régler l'entrée, la sortie et les cibles, et indique où sont décrits les autres réglages.

## Régler l'entrée et la sortie

`[build]` règle le programme qu'utilisent `luna build` et `luna run`. L'`entry` est le script, et l'`output` est le dossier des binaires :

```toml
[package]
name = "greeter"
version = "0.1.0"

[build]
entry = "src/app.lua"
output = "out"
```

Avec ce fichier, `luna run` lance `src/app.lua`, et `luna build` écrit `out/greeter`. Les chemins sont relatifs au projet, et ils ne peuvent pas en sortir.

## Compiler pour plusieurs cibles

`targets` liste les cibles pour lesquelles `luna build` compile. Chaque cible donne un binaire, nommé d'après le paquet, le système d'exploitation et le processeur :

```toml
[build]
targets = ["linux/amd64", "linux/arm64"]
```

Lancer `luna build` dans ce projet écrit deux binaires dans `dist` :

```text
☾ luna build  greeter 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built greeter 0.1.0 in 0.8 s
  dist/greeter-linux-amd64   266 KB
  dist/greeter-linux-arm64   270 KB
```

Les options de `luna build` remplacent ces réglages. Par exemple, `luna build -t linux/rv64` ne compile que pour une seule cible. Voir [Compiler pour un autre processeur](cross.md).

## Choisir l'optimisation

`optimize` accepte `speed` (la valeur par défaut), `size` ou `debug` :

```toml
[build]
optimize = "size"
```

Voir [Rendre un binaire plus petit](size.md) pour l'effet de chaque valeur.

## Régler les tests

`[test]` règle où `luna test` cherche les fichiers, combien de temps chaque fichier peut tourner, et combien tournent en même temps :

```toml
[test]
paths = ["tests"]
timeout = 30
jobs = 4
```

Voir [Organiser et filtrer les tests](tests.md).

## Régler le linter, le formatage et la documentation

`[lint]` règle les niveaux des lints. `[fmt]` règle le style de `luna fmt`. `[doc]` règle le site que compile `luna doc`. Chacun a son propre guide : [Configurer le linter](lint.md), [Formater le code](format.md) et [Documenter votre code](document.md).

## Vérifier le fichier

Luna refuse un fichier qui contient une clé inconnue ou une valeur fausse, avant l'exécution de toute commande. Le message nomme la clé et son code. Par exemple, une clé mal orthographiée donne `E0602`. Voir [Dépannage](../help/troubleshooting.md) et [Luna.toml](../reference/toml.md) pour chaque table et chaque clé.

## Voir aussi

- [Luna.toml](../reference/toml.md) : chaque table et chaque clé, avec son type et sa valeur par défaut.
- [La commande luna](../reference/cli.md) : les options qui remplacent ces réglages.

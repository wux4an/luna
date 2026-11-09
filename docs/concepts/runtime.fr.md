---
title: Exécuter et construire
order: 20
---

# Exécuter et construire

`luna run` et un binaire produit par `luna build` exécutent votre programme sur le même runtime Lua 5.1. Ce runtime est un seul fichier C, `src/runtime/runtime.c`, que les deux chemins utilisent. Il remplit `arg`, affiche une trace d'appels quand le programme échoue et définit le code de sortie, comme le fait le programme `lua` standard. Comme les deux chemins partagent ce code, un programme se comporte de la même façon dans les deux cas.

Ce qui change, c'est d'où viennent les modules et à quoi ressemblent les erreurs.

- **`luna run`** trouve les modules sur le disque, dans le dossier du script et dans son dossier `lib/`. Il affiche aussi les codes d'erreur de luna et la ligne du source, comme le montre [Votre premier programme](../start/hello.md).
- **Un binaire** a ses modules à l'intérieur. Il ne lit jamais un module sur le disque. Il affiche le message Lua et la trace d'appels, sans le cadre de code de luna. Un programme qui échoue de ces deux façons affiche :

  ```text
  luna run:  error[E0204]: attempt to call field 'raed' (a nil value)
  binary:    typo: typo.lua:2: attempt to call field 'raed' (a nil value)
  ```

## Ce que fait luna build

`luna build` fabrique le binaire en ces étapes :

1. Il compile le script en bytecode Lua, à l'intérieur de luna.
2. Il trouve les appels `require` dans le bytecode, et non dans le texte. Un commentaire ou une chaîne ne peut pas ajouter un module. Il suit chaque module de la même façon, donc chaque module dont le programme a besoin est inclus.
3. Il compile la machine virtuelle Lua et le runtime pour la cible, une seule fois. Il garde le résultat dans un cache. Le cache est `LUNA_CACHE_DIR`, ou `$XDG_CACHE_HOME/luna`, ou `~/.cache/luna`.
4. Il écrit un fichier C qui contient le bytecode et une table de modules. Ce fichier C n'a aucun code propre.
5. Il lie le runtime en cache, le fichier C et les modules natifs `@std` que le programme utilise.

Le binaire démarre sans analyser le source. Son bytecode est prêt à être exécuté.

## Pourquoi le binaire est petit

Un binaire contient la machine virtuelle, le runtime, le bytecode et seulement les modules `@std` que le programme requiert. La bibliothèque C est liée statiquement, donc le binaire n'a besoin ni d'un interpréteur ni d'une bibliothèque partagée. Le même projet donne ces tailles :

| Mode | Taille en octets | Utilisez-le quand |
|---|---|---|
| `-O speed` (par défaut) | 272,152 | vous voulez le code le plus rapide |
| `-O size` | 235,192 | vous livrez sur une liaison lente |
| `-O debug` | 1,174,992 | vous déboguez le binaire lui-même |

Les tailles viennent d'un même projet avec un `print` et un module. Un programme qui utilise davantage de modules `@std` est plus gros. Le rapport de construction liste les modules inclus.

## Le compromis

Luna pourrait copier le source dans le binaire et l'analyser au démarrage, comme le font beaucoup d'outils. Il le compile à la place, pour que le démarrage fasse moins de travail, et pour que le binaire ne dépende jamais de la présence d'un fichier source. Le coût est que la construction a besoin de luna. Le binaire seul suffit pour exécuter le programme.

Voir aussi : [Racines et projets](roots.md) pour savoir comment les modules sont trouvés, et [Cibles](targets.md) pour les plateformes.

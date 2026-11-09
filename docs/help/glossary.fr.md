---
title: Glossaire
order: 40
---

# Glossaire

Les mots qu'utilise luna, avec leur sens dans la documentation de luna.

| Terme | Sens |
|---|---|
| binary (binaire) | Un exécutable que `luna build` produit. Il exécute un programme, avec le runtime Lua à l'intérieur. |
| bytecode | La forme compilée d'un fichier Lua, que luna exécute et qu'il range dans chaque binaire. |
| cache | Le dossier où `luna build` garde le runtime compilé et les modules @std. Voir [Variables d'environnement](../reference/environment.md). |
| chunk (morceau) | Un morceau de code Lua chargé et exécuté comme une seule unité. |
| code | L'identifiant que luna affiche avec chaque message, comme `E0299` ou `L1002`. Voir [Codes d'erreur et de lint](../reference/codes.md). |
| doctest | Un exemple dans un commentaire de documentation ou un guide, que luna exécute comme un test. |
| entry (point d'entrée) | Le script que `luna run` démarre, ou que `luna build` transforme en binaire. |
| error convention (convention d'erreur) | La façon dont une fonction de `@std` signale un échec : elle renvoie `nil`, un message et un code. |
| guide | Une page du site de documentation, écrite en Markdown dans le dossier `docs/`. |
| item (élément) | Une fonction, une valeur, un type ou une méthode documentée par `luna doc`. |
| level (niveau) | La sévérité d'un lint : `allow` est silencieux, `warn` est un avertissement et `deny` est une erreur. |
| lint | Une vérification que `luna lint` fait sur le code Lua. |
| LuaLS | Le serveur de langage Lua que luna exécute pour le lint, le formatage, la documentation et la prise en charge des éditeurs. Il est fourni avec luna. |
| module | Un fichier Lua chargé par `require`, ou un module standard de `@std`. |
| mixed module (module mixte) | Un module de @std avec une API Lua par-dessus un noyau natif. Le noyau fait le travail que Lua ne sait pas bien faire. |
| project (projet) | Un dossier qui contient un fichier `Luna.toml`. |
| root (racine) | Le dossier d'un projet : le dossier le plus proche qui contient `Luna.toml`. Les noms de modules sont relatifs à lui. |
| script | Un fichier Lua que `luna run` exécute. |
| static binary (binaire statique) | Un exécutable qui n'a besoin d'aucune bibliothèque partagée sur la machine où il tourne. Luna les construit avec la bibliothèque C musl. |
| target (cible) | Le système d'exploitation et le processeur pour lesquels un binaire est construit, comme `linux/arm64`. Voir [Cibles et modes d'optimisation](../reference/targets.md). |
| task (tâche) | Une unité de travail que [`@std.async`] exécute pendant que d'autres tâches attendent. |
| triple (triplet) | Une cible écrite sous la forme `cpu-vendor-os-environment`, comme `aarch64-unknown-linux-musl`. |

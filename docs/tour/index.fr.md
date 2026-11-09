---
title: Une visite de Lua
order: 20
---

# Une visite de Lua

Cette visite enseigne le Lua que luna exécute. Elle s'adresse aux lecteurs qui connaissent un autre langage de programmation et n'ont jamais utilisé Lua. Chaque page contient des exemples avec les résultats affichés. Exécutez-les, modifiez-les, et regardez ce qui se passe.

Luna exécute Lua 5.1. Les versions plus récentes de Lua ajoutent des fonctions que Lua 5.1 n'a pas, donc du code écrit pour elles peut ne pas tourner ici. La page [Pièges de Lua 5.1](gotchas.md) liste les différences qui surprennent le plus.

Pour exécuter un exemple, enregistrez-le dans un fichier et passez ce fichier à `luna run` :

```sh
luna run example.lua
```

Les pages suivent cet ordre :

1. [Valeurs et chaînes](values.md)
2. [Tables](tables.md)
3. [Fonctions et fermetures](functions.md)
4. [Structures de contrôle et boucles](control.md)
5. [Erreurs](errors.md)
6. [Modules et require](modules.md)
7. [Métatables et objets](objects.md)
8. [Coroutines](coroutines.md)
9. [Pièges de Lua 5.1](gotchas.md)

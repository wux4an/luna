---
title: Visite de Lua
order: 20
---

# Visite de Lua

Cette visite présente tout le langage Lua 5.1 que luna exécute. Elle s'adresse aux lecteurs qui connaissent un autre langage de programmation et n'ont jamais utilisé Lua. À la fin, vous savez lire et écrire n'importe quel programme Lua 5.1, et vous savez comment se comporte chaque fonctionnalité.

Chaque page contient de petits exemples avec les résultats affichés. Exécutez-les, modifiez-les et observez ce qui se passe. Chaque page se suffit à elle-même : vous pouvez les lire dans n'importe quel ordre, mais l'ordre ci-dessous part des bases pour aller vers les sujets avancés.

Luna exécute Lua 5.1. Les versions ultérieures de Lua ajoutent des fonctionnalités que Lua 5.1 ne possède pas, donc le code écrit pour elles peut ne pas tourner ici. La page [Pièges de Lua 5.1](gotchas.md) liste les différences qui surprennent le plus.

Pour exécuter un exemple, enregistrez-le dans un fichier et transmettez ce fichier à `luna run` :

```sh
luna run example.lua
```

Les pages suivent cet ordre :

1. [Valeurs et types](values.md)
2. [Variables, portée et opérateurs](variables.md)
3. [Tables](tables.md)
4. [Fonctions](functions.md)
5. [Structures de contrôle](control.md)
6. [Chaînes et motifs](strings.md)
7. [Erreurs](errors.md)
8. [Modules et require](modules.md)
9. [Métatables et objets](objects.md)
10. [Coroutines](coroutines.md)
11. [Pièges de Lua 5.1](gotchas.md)

La commande `luna --tour` sert la documentation de luna, y compris cette visite, sur votre ordinateur.

Suite : [Valeurs et types](values.md).

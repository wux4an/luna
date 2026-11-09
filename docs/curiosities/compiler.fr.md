---
title: Un compilateur C à l'intérieur
order: 30
---

# Un compilateur C à l'intérieur

`luna cc` est un compilateur C complet, et `luna c++` est un compilateur C++ complet. Les deux sont Clang. L'éditeur de liens est LLD. Les deux sont à l'intérieur de l'exécutable `luna`, donc ils tournent avec un environnement vide et n'ont pas besoin de `PATH` :

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

```text
Hello from C
```

Les versions sont celles avec lesquelles luna a été construit :

```sh
luna cc --version
luna ld.lld --version
```

```text
Alpine clang version 22.1.3
LLD 22.1.3 (compatible with GNU linkers)
```

La ligne de Clang indique `Alpine` parce que le compilateur est construit à partir des sources LLVM d'Alpine Linux. Luna fixe la version exacte dans `scripts/alpine.lock`.

## Comment les pièces s'exécutent

Le pilote de Clang travaille en deux étapes. Il transforme vos options en une liste de tâches, puis il exécute chaque tâche. Luna garde les deux étapes à l'intérieur de lui-même :

- **Les tâches de compilation** relancent luna, avec une option qui lui demande de compiler un seul fichier. Un plantage de compilation n'arrête que cette tâche, et chaque tâche démarre avec un état global propre, comme le ferait un Clang séparé.
- **La tâche d'édition de liens** lance LLD, qui est aussi à l'intérieur de luna.

Le compilateur n'exécute aucun programme autre que lui-même. C'est la règle qui rend possible [un seul binaire](../concepts/binary.md) : rien sur votre machine n'est appelé.

## Les valeurs par défaut sont dans un fichier

Les valeurs par défaut de chaque cible se trouvent dans un fichier de configuration Clang, `luna.cfg`, à l'intérieur du bundle de la cible. Son chemin s'affiche dans la sortie de `luna cc --version`. Pour `x86_64`, il définit le sysroot, qui contient la bibliothèque C et ses en-têtes. Il choisit compiler-rt et libunwind comme bibliothèques d'exécution, libc++ comme bibliothèque C++, LLD comme éditeur de liens, et la liaison statique. Vous pouvez lire ce fichier pour voir exactement ce qu'une construction utilise.

## Les autres outils

Luna contient aussi les outils LLVM qui accompagnent un compilateur, avec les mêmes arguments que leurs programmes d'origine :

- `ar` crée des bibliothèques statiques, et `ranlib` les indexe.
- `nm` liste les symboles d'un fichier objet.
- `objcopy` et `strip` modifient les fichiers objets.
- `readelf` montre la structure d'un fichier ELF, comme `luna readelf -h dist/hello`.

## Ce qu'un binaire statique ne peut pas faire

Un binaire statique n'a pas de chargeur dynamique, donc certains sanitizers ne peuvent pas y tourner. Luna les refuse quand vous les demandez :

```text
luna: error: -fsanitize=address is not supported in static binaries: its runtime needs the dynamic loader.
```

Le sanitizer de comportement indéfini, `-fsanitize=undefined`, fonctionne, de même que la couverture de code et les options de profilage.

Voir aussi : [Auto-compilation](selfhosting.md), où le compilateur se construit lui-même.

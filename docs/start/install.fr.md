---
title: Installer luna
order: 10
---

# Installer luna

À la fin, vous avez un exécutable `luna`, et `luna --version` affiche sa version. Luna n'a pas encore de version publiée : vous le compilez donc depuis les sources, sur Linux x86_64.

Il vous faut deux programmes sur votre machine :

- **xmake**, l'outil de compilation. Installez-le depuis [xmake.io](https://xmake.io).
- **Docker**. La compilation lance un conteneur Alpine Linux qui compile le compilateur de luna.

Rien d'autre n'est nécessaire. La compilation n'utilise aucun compilateur de votre système.

1. Clonez le dépôt et entrez dedans.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compilez luna.

   ```sh
   xmake
   ```

   La première compilation prend beaucoup de temps, car elle compile LLVM et Clang dans le conteneur. Les compilations suivantes réutilisent ce travail.

3. Vérifiez la version.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

## Où se trouve l'exécutable

`xmake` écrit l'exécutable dans `./luna`, à la racine du dépôt. L'exécutable fait environ 257 MiB, car le compilateur est à l'intérieur.

Luna trouve ses fichiers dans un dossier `lib/luna/`. Il le cherche à côté de l'exécutable et dans les trois dossiers au-dessus. Gardez `lib/` à côté de `luna`, et ne déplacez pas l'exécutable seul.

Pour lancer `luna` depuis n'importe où, reliez-le dans un dossier de votre `PATH` :

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna" ~/.local/bin/luna
luna --version
```

Un lien symbolique fonctionne, car luna trouve le dossier du programme qu'il exécute réellement.

## Cibles

La compilation par défaut inclut seulement le bundle pour Linux x86_64. Pour compiler des programmes pour une autre cible Linux, compilez aussi son bundle :

```sh
xmake bundle aarch64   # programs for linux/arm64
xmake bundle riscv64   # programs for linux/rv64
```

Chaque bundle contient la bibliothèque C, ses en-têtes et les bibliothèques d'exécution pour une cible. Il vous faut le bundle avant de compiler pour sa cible.

## Lancer les tests (facultatif)

`xmake smoke` lance chaque test. Les tests tournent avec un environnement vide, ce qui montre que luna n'a besoin de rien de votre système. L'exécution prend un certain temps.

Suite : [Votre premier programme](hello.md).

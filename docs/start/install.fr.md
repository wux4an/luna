---
title: Installer luna
order: 10
---

# Installer luna

À la fin, vous avez un exécutable `luna`, et `luna --version` affiche sa version. La première version publiée est **Alba** (0.1.0). Luna s'exécute sous Linux (amd64, arm64 et riscv64) ; il compile des programmes pour d'autres systèmes, comme le dit [Targets](#targets).

Vous pouvez télécharger une version publiée, ou compiler luna depuis les sources.

## Télécharger une version publiée

1. Téléchargez l'archive de votre architecture, et le fichier des sommes de contrôle. Utilisez `linux-arm64` ou `linux-rv64` à la place de `linux-amd64` pour ces machines.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/luna-0.1.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/SHA256SUMS
   ```

2. Vérifiez l'archive avec les sommes de contrôle. La commande affiche `OK` pour elle.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Décompressez-la et mettez le répertoire dans votre `PATH`.

   ```sh
   tar -xzf luna-0.1.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.1.0-linux-amd64:$PATH"
   ```

4. Vérifiez la version.

   ```sh
   luna --version
   ```

   ```text
   luna 0.1.0 Alba (c29636b)
   ```

Le répertoire contient `luna` et son `lib/`. Luna trouve ses fichiers dans un répertoire `lib/luna/`, à côté de l'exécutable et dans les trois répertoires au-dessus, donc gardez `lib/` à côté de `luna` et ne déplacez pas l'exécutable seul. Un lien symbolique vers `luna` fonctionne, car luna trouve le répertoire du programme qu'il exécute réellement :

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.1.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna est un programme statique. Il n'a besoin de rien d'autre sur votre machine et n'utilise aucun compilateur de votre système.

## Compiler depuis les sources

Il vous faut un seul programme : **xmake**, l'outil de compilation. Installez-le depuis [xmake.io](https://xmake.io).

1. Clonez le dépôt et placez-vous dedans.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compilez luna.

   ```sh
   xmake
   ```

   La première compilation est longue. Elle télécharge la graine, qui est la version Alba, et la vérifie avec la somme figée dans `scripts/seed.lock`. La graine compile ensuite le backend de luna, qui est LLVM, Clang et LLD, à partir des paquets d'Alpine et des sources de LLVM, et compile luna avec lui. Les compilations suivantes réutilisent ce travail.

3. Vérifiez la version.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

`xmake` écrit l'exécutable dans `./luna`, à la racine du dépôt. L'exécutable pèse environ 257 MiB, parce que le compilateur est à l'intérieur.

Docker n'est pas nécessaire. C'est une autre façon de compiler luna, à partir de rien et sans luna antérieur : `xmake f --gen0=docker`. Le projet s'en sert pour vérifier que la graine est honnête.

## Targets

`luna build` crée des exécutables statiques pour ces targets avec le même `luna`, depuis n'importe laquelle :

- Linux : `linux/amd64`, `linux/arm64` et `linux/rv64`.
- Windows : `windows/amd64`.
- macOS : `macos/arm64` et `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

Les bundles avec la bibliothèque C, ses en-têtes et les bibliothèques de runtime de chaque target viennent avec la version publiée et avec une compilation depuis les sources. Vous n'installez rien pour une target.

## Lancer les tests (facultatif)

`xmake smoke` lance tous les tests. Les tests s'exécutent avec un environnement vide, ils montrent donc que luna n'a besoin de rien de votre système. L'exécution prend un certain temps.

Suite : [Votre premier programme](hello.md).

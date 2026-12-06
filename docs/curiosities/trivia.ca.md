---
title: Petits fets
order: 50
---

# Petits fets

Aquests fets són petits, i cadascun és cert per a luna avui. Són aquí perquè els puguis trobar quan els necessitis.

## La versió

`luna --version` imprimeix `luna 0.1.0 creciente (3f9c2a1)`: la versió cap a la qual es treballa, `creciente` (creixent, com la lluna) per a un build d'un commit que no és un release, i el commit. Un release imprimeix només `luna 0.1.0 (3f9c2a1)`. `luna version` imprimeix la mateixa línia i `luna version --verbose` tots els camps: el commit, les versions de Lua i de LLVM, el target i l'API del backend (la interfície entre les dues capes de luna).

## Noms de les eines

Un enllaç simbòlic anomenat `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` o `readelf` fa que luna actuï com aquella eina. L'enllaç n'hi ha prou. Luna troba els seus propis fitxers a partir de la seva ubicació real, de manera que l'enllaç pot viure en qualsevol directori:

```sh
ln -s "$PWD/luna" ~/.local/bin/cc
cc --version
```

```text
Alpine clang version 22.1.3
```

## Completat de la shell

`luna completion bash`, `luna completion zsh` i `luna completion fish` imprimeixen un script de completat per a cada shell. Escriu-lo al lloc on la shell busca els completats, i la shell completarà les ordres i les opcions de luna.

## Llengües

L'ajuda i els missatges de luna segueixen la variable `LUNA_LANG`. El valor `es` dona l'espanyol, i `fr`, `it`, `pt`, `ro` i `ca` també hi són disponibles. La línia de versió no es tradueix:

```sh
LUNA_LANG=es luna help run
```

```text
Ejecuta un script Lua, o la entrada del proyecto
```

## Les explicacions accepten noms i codis

`luna --explain` accepta un codi d'error, com `E0201`, i accepta el nom del codi, com `call-nil`. Tots dos donen la mateixa explicació.

## Els arguments de l'script

En un script, `arg[0]` és el nom que has escrit, i `arg[1]` i la resta són els arguments. Els mateixos valors arriben amb `...` al fragment principal. Un script executat com `luna run digest.lua access.log` veu `digest.lua` com a `arg[0]` i `access.log` com a `arg[1]`.

## Els exemples dels comentaris són proves

`luna test` també executa els exemples dels comentaris de documentació dels teus mòduls. Un comentari que mostra `greet.hello("Luna") --> "Hello, Luna!"` es comprova en cada execució. [El teu primer projecte](../start/project.md) en mostra un com una prova que passa.

## Noms de Lua 5.1 que encara existeixen

`unpack` és una funció global a luna, com a Lua 5.1, i `table.unpack` no ho és. Les funcions obsoletes `table.getn` i `math.mod` encara existeixen. Al teu codi, escriu `#` en lloc de `table.getn`, i `math.fmod` en lloc de `math.mod`.

## L'executable és gran a propòsit

El fitxer `luna` ocupa uns 257 MiB, perquè el compilador hi és a dins. [Un sol binari](../concepts/binary.md) explica aquesta decisió.

Vegeu també: [Trampes de Lua 5.1](../tour/gotchas.md) per a les diferències que més importen.

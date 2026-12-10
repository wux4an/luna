---
title: Instal·la luna
order: 10
---

# Instal·la luna

Al final tindràs un executable `luna`, i `luna --version` imprimeix la seva versió. La versió publicada actual és **Lucero** (0.2.0), la primera beta. Luna s'executa a Linux (amd64, arm64 i riscv64), macOS (silici d'Apple i Intel) i Windows (amd64, Windows 10 versió 1903 o posterior), i compila programes per a més sistemes, com diu [Targets](#targets).

Hi ha tres maneres: l'instal·lador, un arxiu de versió que descarregues tu mateix, o una compilació des del codi font.

## Usa l'instal·lador

L'instal·lador descarrega la versió, la comprova amb el `SHA256SUMS` de la versió, la descomprimeix en un sol directori i no canvia res més de la teva màquina. Mai no edita els fitxers del teu shell: n'imprimeix la línia per al teu `PATH` (a Windows, pregunta abans).

A Linux i macOS:

```sh
curl -fsSL https://lunabox.org/install.sh | sh
```

A Windows, a PowerShell:

```powershell
irm https://lunabox.org/install.ps1 | iex
```

luna va a `$HOME/.luna` (`%USERPROFILE%\.luna` a Windows). Dins d'aquest prefix, `versions/<version>/` conté `luna` i el seu `lib/`, i `bin/luna` és un enllaç cap a ell (a Windows, `current` és una junction a la versió, i `current` és el que va al teu `PATH`). Afegeix al teu `PATH` el directori que t'indica, obre un terminal nou i comprova la versió:

```sh
luna --version
```

```text
luna 0.2.0 Lucero (<commit>)
```

Els dos instal·ladors tenen les mateixes dues opcions. Cadascun també llegeix una variable d'entorn, que l'opció substitueix.

| Opció | Variable | Significat |
|---|---|---|
| `--prefix DIR` (Windows: `-Prefix DIR`) | `LUNA_HOME` | On va luna. El valor per defecte és `$HOME/.luna`. |
| `--version V` (Windows: `-Version V`) | `LUNA_VERSION` | La versió a instal·lar, com `0.2.0`. El valor per defecte és la més recent. |

Les opcions arriben a l'script després de `sh -s --`:

```sh
curl -fsSL https://lunabox.org/install.sh | sh -s -- --prefix ~/tools/luna --version 0.2.0
```

A Windows, passa les opcions a l'script com a bloc d'script. `-AddToPath` afegeix luna al teu `PATH` d'usuari sense preguntar, i `-NoPath` mai no el toca:

```powershell
& ([scriptblock]::Create((irm https://lunabox.org/install.ps1))) -Prefix D:\luna -Version 0.2.0 -NoPath
```

L'instal·lador de Unix necessita `curl` o `wget`, `tar`, `gzip` i `sha256sum` o `shasum`, i els comprova abans de descarregar res. Tria l'arxiu del teu sistema i arquitectura. Torna a executar-lo per actualitzar: instal·la la versió nova, fa que `bin/luna` apunti a ella i elimina l'antiga.

## Descarrega un arxiu

Cada versió té un arxiu per sistema, i `SHA256SUMS` amb les seves sumes de comprovació. Els arxius de 0.2.0 són:

| Sistema | Arxiu |
|---|---|
| Linux | `luna-0.2.0-linux-amd64.tar.gz`, `luna-0.2.0-linux-arm64.tar.gz`, `luna-0.2.0-linux-rv64.tar.gz` |
| macOS | `luna-0.2.0-macos-arm64.tar.gz`, `luna-0.2.0-macos-amd64.tar.gz` |
| Windows | `luna-0.2.0-windows-amd64.zip` |

Són a la [pàgina de versions](https://github.com/wux4an/luna/releases/tag/v0.2.0). Cadascun conté un directori amb `luna` (`luna.exe` a Windows), el seu `lib/` i la `LICENSE`.

1. Descarrega l'arxiu de la teva màquina i el fitxer amb les sumes de comprovació. Canvia el nom de l'arxiu de sota pel teu.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/luna-0.2.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/SHA256SUMS
   ```

2. Comprova l'arxiu amb les sumes de comprovació. L'ordre imprimeix `OK` per a ell. A macOS, fes servir `shasum -a 256` en lloc de `sha256sum`.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Descomprimeix-lo i posa el directori al teu `PATH`.

   ```sh
   tar -xzf luna-0.2.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.2.0-linux-amd64:$PATH"
   ```

4. Comprova la versió.

   ```sh
   luna --version
   ```

A Windows, a PowerShell, els mateixos passos són aquests. Compara el hash que imprimeix `Get-FileHash` amb la línia de l'arxiu a `SHA256SUMS`:

```powershell
Invoke-WebRequest https://github.com/wux4an/luna/releases/download/v0.2.0/luna-0.2.0-windows-amd64.zip -OutFile luna-0.2.0-windows-amd64.zip
Invoke-WebRequest https://github.com/wux4an/luna/releases/download/v0.2.0/SHA256SUMS -OutFile SHA256SUMS
Get-FileHash luna-0.2.0-windows-amd64.zip -Algorithm SHA256
Expand-Archive luna-0.2.0-windows-amd64.zip -DestinationPath .
$env:Path = "$PWD\luna-0.2.0-windows-amd64;$env:Path"
luna --version
```

Luna troba els seus fitxers en un directori `lib/luna/`, al costat de l'executable i en els tres directoris que hi ha per sobre, així que mantén `lib/` al costat de `luna` i no moguis l'executable sol. A Linux i macOS, un enllaç simbòlic a `luna` funciona, perquè luna troba el directori del programa que realment executa:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.2.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna és un programa estàtic. No necessita res més a la teva màquina i no fa servir cap compilador del teu sistema.

## Compila des del codi font

Necessites un programa: **xmake**, l'eina de compilació. Instal·la'l des de [xmake.io](https://xmake.io). `xmake` compila luna a Linux; per a macOS i Windows, fes servir una versió publicada.

1. Clona el repositori i entra-hi.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compila luna.

   ```sh
   xmake
   ```

   La primera compilació triga molt. Descarrega la llavor, que és la versió Alba (0.1.0), i la comprova amb la suma fixada a `scripts/seed.lock`. Després la llavor compila el backend de luna, que és LLVM, Clang i LLD, a partir dels paquets d'Alpine i del codi font de LLVM, i compila luna amb ell. Les compilacions següents reutilitzen aquesta feina.

3. Comprova la versió.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.2.0 creciente (<commit>)
   ```

`xmake` escriu l'executable a `./luna`, a l'arrel del repositori. L'executable pesa uns 257 MiB, perquè el compilador hi va dins. Una compilació des d'un commit que no és una versió publicada diu `creciente` (creixent) en lloc del nom de la versió.

Docker no cal. És una manera més de compilar luna, des de zero i sense cap luna anterior: `xmake f --gen0=docker`. És com el projecte comprova que la llavor és honesta.

## Targets

`luna build` crea executables estàtics per a aquests targets amb el mateix `luna`, des de qualsevol d'ells:

- Linux: `linux/amd64`, `linux/arm64` i `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` i `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

Els bundles amb la biblioteca C, les seves capçaleres i les biblioteques de runtime de cada target vénen amb la versió publicada i amb una compilació des del codi font. No cal instal·lar res per a un target.

## Executa les proves (opcional)

`xmake smoke` executa totes les proves. Les proves s'executen amb un entorn buit, així que demostren que luna no necessita res del teu sistema. L'execució triga una estona.

Següent: [El teu primer programa](hello.md).

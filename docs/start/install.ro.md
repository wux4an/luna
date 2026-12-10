---
title: Instalează luna
order: 10
---

# Instalează luna

La final vei avea un executabil `luna`, iar `luna --version` îi afișează versiunea. Versiunea curentă este **Lucero** (0.2.0), prima versiune beta. Luna rulează pe Linux (amd64, arm64 și riscv64), macOS (Apple silicon și Intel) și Windows (amd64, Windows 10 versiunea 1903 sau mai nouă), iar compilează programe pentru mai multe sisteme, după cum spune [Targets](#targets).

Există trei moduri: instalatorul, o arhivă a versiunii pe care o descarci singur sau o compilare din codul sursă.

## Folosește instalatorul

Instalatorul descarcă versiunea, o verifică față de `SHA256SUMS` al versiunii, o dezarhivează într-un singur director și nu schimbă nimic altceva pe mașina ta. Nu modifică niciodată fișierele shell-ului tău: afișează linia pentru `PATH` (pe Windows întreabă mai întâi).

Pe Linux și macOS:

```sh
curl -fsSL https://lunabox.org/install.sh | sh
```

Pe Windows, în PowerShell:

```powershell
irm https://lunabox.org/install.ps1 | iex
```

luna ajunge în `$HOME/.luna` (`%USERPROFILE%\.luna` pe Windows). În acel prefix, `versions/<version>/` conține `luna` și `lib/` său, iar `bin/luna` este o legătură către el (pe Windows, `current` este un junction către versiune, iar `current` este cel care intră în `PATH`). Adaugă în `PATH` directorul indicat, deschide un terminal nou și verifică versiunea:

```sh
luna --version
```

```text
luna 0.2.0 Lucero (<commit>)
```

Ambii instalatori primesc aceleași două opțiuni. Fiecare citește și o variabilă de mediu, pe care opțiunea o suprascrie.

| Opțiune | Variabilă | Sens |
|---|---|---|
| `--prefix DIR` (Windows: `-Prefix DIR`) | `LUNA_HOME` | Unde ajunge luna. Implicit este `$HOME/.luna`. |
| `--version V` (Windows: `-Version V`) | `LUNA_VERSION` | Versiunea de instalat, de exemplu `0.2.0`. Implicit este ultima. |

Opțiunile ajung la script după `sh -s --`:

```sh
curl -fsSL https://lunabox.org/install.sh | sh -s -- --prefix ~/tools/luna --version 0.2.0
```

Pe Windows, dă opțiunile scriptului ca un bloc de script. `-AddToPath` adaugă luna în `PATH`-ul utilizatorului fără să întrebe, iar `-NoPath` nu îl atinge niciodată:

```powershell
& ([scriptblock]::Create((irm https://lunabox.org/install.ps1))) -Prefix D:\luna -Version 0.2.0 -NoPath
```

Instalatorul pentru Unix are nevoie de `curl` sau `wget`, `tar`, `gzip` și `sha256sum` sau `shasum` și le verifică înainte să descarce ceva. Alege arhiva sistemului și arhitecturii tale. Rulează-l din nou ca să actualizezi: instalează versiunea nouă, îi îndreaptă `bin/luna` și o șterge pe cea veche.

## Descarcă o arhivă

Fiecare versiune are câte o arhivă pentru fiecare sistem și `SHA256SUMS` cu sumele lor. Arhivele lui 0.2.0 sunt:

| Sistem | Arhivă |
|---|---|
| Linux | `luna-0.2.0-linux-amd64.tar.gz`, `luna-0.2.0-linux-arm64.tar.gz`, `luna-0.2.0-linux-rv64.tar.gz` |
| macOS | `luna-0.2.0-macos-arm64.tar.gz`, `luna-0.2.0-macos-amd64.tar.gz` |
| Windows | `luna-0.2.0-windows-amd64.zip` |

Sunt pe [pagina versiunilor](https://github.com/wux4an/luna/releases/tag/v0.2.0). Fiecare conține un singur director cu `luna` (`luna.exe` pe Windows), `lib/` său și `LICENSE`.

1. Descarcă arhiva mașinii tale și fișierul cu sumele de control. Schimbă numele arhivei de mai jos cu al tău.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/luna-0.2.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/SHA256SUMS
   ```

2. Verifică arhiva față de sumele de control. Comanda afișează `OK` pentru ea. Pe macOS, folosește `shasum -a 256` în locul lui `sha256sum`.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Dezarhivează-o și pune directorul în `PATH`.

   ```sh
   tar -xzf luna-0.2.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.2.0-linux-amd64:$PATH"
   ```

4. Verifică versiunea.

   ```sh
   luna --version
   ```

Pe Windows, în PowerShell, pașii sunt aceștia. Compară hash-ul pe care îl afișează `Get-FileHash` cu linia arhivei din `SHA256SUMS`:

```powershell
Invoke-WebRequest https://github.com/wux4an/luna/releases/download/v0.2.0/luna-0.2.0-windows-amd64.zip -OutFile luna-0.2.0-windows-amd64.zip
Invoke-WebRequest https://github.com/wux4an/luna/releases/download/v0.2.0/SHA256SUMS -OutFile SHA256SUMS
Get-FileHash luna-0.2.0-windows-amd64.zip -Algorithm SHA256
Expand-Archive luna-0.2.0-windows-amd64.zip -DestinationPath .
$env:Path = "$PWD\luna-0.2.0-windows-amd64;$env:Path"
luna --version
```

Luna își găsește fișierele într-un director `lib/luna/`, lângă executabil și în cele trei directoare de deasupra lui, așa că păstrează `lib/` lângă `luna` și nu muta executabilul singur. Pe Linux și macOS o legătură simbolică la `luna` funcționează, pentru că luna găsește directorul programului pe care îl rulează de fapt:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.2.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna este un program static. Nu are nevoie de nimic altceva pe mașina ta și nu folosește niciun compilator din sistemul tău.

## Compilează din codul sursă

Ai nevoie de un singur program: **xmake**, instrumentul de compilare. Instalează-l de pe [xmake.io](https://xmake.io). `xmake` compilează luna pe Linux; pentru macOS și Windows, folosește o versiune publicată.

1. Clonează depozitul și intră în el.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Compilează luna.

   ```sh
   xmake
   ```

   Prima compilare durează mult. Descarcă sămânța, adică versiunea Alba (0.1.0), și o verifică cu suma fixată în `scripts/seed.lock`. Apoi sămânța compilează backend-ul lunei, adică LLVM, Clang și LLD, din pachetele Alpine și din codul sursă LLVM, și compilează luna cu el. Compilările următoare refolosesc această muncă.

3. Verifică versiunea.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.2.0 creciente (<commit>)
   ```

`xmake` scrie executabilul în `./luna`, în rădăcina depozitului. Executabilul are circa 257 MiB, pentru că are compilatorul în interior. O compilare dintr-un commit care nu este o versiune publicată spune `creciente` (în creștere) în locul numelui versiunii.

Docker nu este necesar. Este încă un mod de a compila luna, de la zero și fără o luna anterioară: `xmake f --gen0=docker`. Așa verifică proiectul că sămânța este cinstită.

## Targets

`luna build` creează executabile statice pentru aceste ținte, cu aceeași `luna`, din oricare dintre ele:

- Linux: `linux/amd64`, `linux/arm64` și `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` și `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

Bundle-urile cu biblioteca C, antetele ei și bibliotecile de runtime ale fiecărei ținte vin cu versiunea publicată și cu o compilare din codul sursă. Nu instalezi nimic pentru o țintă.

## Rulează testele (opțional)

`xmake smoke` rulează toate testele. Testele rulează cu un mediu gol, deci arată că luna nu are nevoie de nimic din sistemul tău. Rularea durează ceva timp.

Următorul: [Primul tău program](hello.md).

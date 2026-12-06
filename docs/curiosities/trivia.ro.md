---
title: Fapte mărunte
order: 50
---

# Fapte mărunte

Aceste fapte sunt mici, iar fiecare este adevărată pentru luna de astăzi. Sunt adunate aici ca să le găsești când ai nevoie de ele.

## Versiunea

`luna --version` afișează `luna 0.1.0 creciente (3f9c2a1)`: versiunea spre care se lucrează, `creciente` (crescătoare, ca luna) pentru un build al unui commit care nu este o release, și commitul. O release afișează doar `luna 0.1.0 (3f9c2a1)`. `luna version` afișează aceeași linie, iar `luna version --verbose` toate câmpurile: commitul, versiunile Lua și LLVM, ținta și API-ul backend-ului (interfața dintre cele două straturi ale lunii).

## Numele uneltelor

Un link simbolic numit `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` sau `readelf` face ca luna să acționeze ca acea unealtă. Linkul este suficient. Luna își găsește fișierele din locul ei real, deci linkul poate fi în orice director:

```sh
ln -s "$PWD/luna" ~/.local/bin/cc
cc --version
```

```text
Alpine clang version 22.1.3
```

## Completarea în shell

`luna completion bash`, `luna completion zsh` și `luna completion fish` afișează un script de completare pentru fiecare shell. Scrie-l în locul unde shell-ul tău caută completările, iar shell-ul completează comenzile și opțiunile lunii.

## Limbi

Ajutorul și mesajele lunii urmează variabila `LUNA_LANG`. Valoarea `es` dă spaniola, iar `fr`, `it`, `pt`, `ro` și `ca` sunt disponibile și ele. Linia versiunii nu este tradusă:

```sh
LUNA_LANG=es luna help run
```

```text
Ejecuta un script Lua, o la entrada del proyecto
```

## Explicațiile acceptă și nume, nu doar coduri

`luna --explain` acceptă un cod de eroare, cum ar fi `E0201`, și acceptă și numele codului, cum ar fi `call-nil`. Ambele dau aceeași explicație.

## Argumentele scriptului

Într-un script, `arg[0]` este numele pe care l-ai scris, iar `arg[1]` și restul sunt argumentele. Aceleași valori ajung prin `...` în bucata principală. Un script rulat ca `luna run digest.lua access.log` vede `digest.lua` ca `arg[0]` și `access.log` ca `arg[1]`.

## Exemplele din comentarii sunt teste

`luna test` rulează și exemplele din comentariile de documentație ale modulelor tale. Un comentariu care arată `greet.hello("Luna") --> "Hello, Luna!"` este verificat la fiecare rulare. [Primul tău proiect](../start/project.md) arată unul dintre ele ca test care trece.

## Nume din Lua 5.1 care încă există

`unpack` este o funcție globală în luna, ca în Lua 5.1, iar `table.unpack` nu există. Funcțiile învechite `table.getn` și `math.mod` există încă. În codul tău, scrie `#` în loc de `table.getn` și `math.fmod` în loc de `math.mod`.

## Executabilul este mare intenționat

Fișierul `luna` are aproximativ 257 MiB, pentru că în el se află compilatorul. [Un singur binar](../concepts/binary.md) explică această alegere.

Vezi și: [Capcanele Lua 5.1](../tour/gotchas.md) pentru diferențele care contează cel mai mult.

---
title: Un singur binar
order: 10
---

# Un singur binar

Luna este un singur executabil. Conține mașina virtuală Lua 5.1, biblioteca standard, linia de comandă și un compilator complet C și C++. Compilatorul este Clang, cu LLVM pentru generarea codului și LLD pentru linkare. Fișierul are aproximativ 257 MiB, iar cea mai mare parte este compilatorul.

Luna este construită în două straturi. Stratul din față este C și Lua: mașina virtuală, modulele `@std` și comenzile. Stratul din spate este C++: compilatorul, construit o singură dată din surse fixate. Cele două straturi comunică printr-o interfață C mică, care transmite liste simple de argumente. Niciun tip C++ nu trece prin ea.

## De ce nu există unelte de pe sistemul gazdă

Luna nu apelează niciodată un program instalat pe mașina ta. Nu are nevoie de `cc`, `ld`, `ar` sau de un `PATH`. Poți verifica acest lucru rulând compilatorul cu un mediu gol:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

Compilatorul din luna își planifică munca la fel ca Clang. Fiecare pas de compilare rulează din nou luna, într-un mod care compilează un singur fișier. Pasul de linkare rulează LLD, care de asemenea se află în luna. Compilatorul nu rulează niciun alt program.

Alternativa este designul obișnuit, în care un driver de compilare apelează `cc`, `ld` și `ar` ale sistemului. Acel design dă un executabil mic și folosește uneltele pe care le ai deja. Înseamnă însă și că rezultatul depinde de ce este instalat, iar fiecare mașină trebuie să aibă versiunile potrivite înainte ca orice să se construiască. Luna a ales cealaltă variantă. Aceleași surse dau aceiași octeți, oricare ar fi calea proiectului sau directorul din care construiești.

## Costul

Executabilul este mare. Îl construiești o singură dată, din surse, cu xmake și Docker. După aceea nu are nevoie de nimic altceva ca să ruleze: păstrează-l împreună cu directorul `lib/` și funcționează. Prima construire a unui program pentru o țintă poate dura minute, pentru că luna compilează fiecare modul standard pe care îl folosește programul, pentru acea țintă. Construirile ulterioare reutilizează cache-ul.

## Părțile binarului

- **Mașina virtuală și comenzile.** Comanda `luna` este un program Lua construit pe `@std.cli`, deci ajutorul și erorile ei se potrivesc cu cele ale bibliotecii standard.
- **Compilatorul.** `luna cc` și `luna c++` acceptă argumentele Clang. `luna ar`, `ranlib`, `nm`, `objcopy`, `strip` și `readelf` sunt uneltele LLVM, cu aceleași argumente.
- **Datele.** Pachetele de ținte, cu biblioteca C și anteturile pentru fiecare țintă, sunt fișiere lângă executabil, în `lib/luna/`. Luna le găsește din locul ei, deci și un link simbolic către `luna` funcționează.

Vezi și: [Rulare și construire](runtime.md) pentru modul în care programul tău devine un binar și [Un compilator C în interior](../curiosities/compiler.md) pentru compilator.

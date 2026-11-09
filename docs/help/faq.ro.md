---
title: Întrebări
order: 10
---

# Întrebări

## Ce este luna?

Luna este un runtime și un toolchain Lua 5.1 într-un singur executabil static. `luna run` rulează un script Lua. `luna build` transformă un program într-un binar static care rulează singur, fără să fie instalat altceva.

## Trebuie să instalez mai întâi Lua?

Nu. Executabilul `luna` conține Lua 5.1.5, bibliotecile lui standard și modulele din @std. `luna build` pune același runtime în fiecare binar pe care îl face.

## Am nevoie de un compilator C?

Nu. Luna conține Clang, LLVM și LLD. Nu rulează niciodată o unealtă din sistemul tău. `luna cc` și `luna c++` sunt compilatoare complete integrate în `luna`.

## Pot descărca o versiune lansată?

Nu încă. Luna nu are versiuni precompilate. Construiește-o din sursă cu xmake și Docker, după cum descrie README-ul depozitului.

## Pentru ce sisteme poate construi luna?

Luna construiește binare Linux care folosesc biblioteca C musl, pentru `linux/amd64`, `linux/arm64` și `linux/rv64`. Windows, macOS și WebAssembly sunt planificate, nu disponibile. Vezi [Ținte și moduri de optimizare](../reference/targets.md).

## Cât de mare este un binar?

Un program care apelează `print` are 271,672 de octeți cu `-O speed` implicit, adică aproximativ 265 KiB. Această versiune a lunii l-a măsurat pe `linux/amd64`. Cu `-O size` are aproximativ 230 KiB. Vezi [Fă un binar mai mic](../guides/size.md).

## Luna este stabilă?

Nu. Luna este pre-alpha. Comenzile, steagurile și rezultatele pot să se schimbe de la o versiune la alta. Funcțiile pe care README-ul le marchează ca finalizate funcționează și au teste.

## Luna rulează codul meu Lua 5.1?

Da. Luna rulează Lua 5.1.5, deci codul scris pentru Lua 5.1 rulează în `luna run` și în binare. Lua 5.1 nu are operatori pe biți și nici întregi pe 64 de biți. [`@std.bit`] și [`@std.int64`] le oferă.

## Luna are manager de pachete?

Nu. `luna add` și `luna tidy` nu sunt implementate încă. Modulele proprii ale unui proiect sunt fișiere Lua din proiect. Biblioteca standard, @std, este deja integrată.

## Unde își păstrează luna cache-ul?

Luna folosește `LUNA_CACHE_DIR` când este setată. Altfel folosește `$XDG_CACHE_HOME/luna`, iar apoi `$HOME/.cache/luna`. Vezi [Variabile de mediu](../reference/environment.md).

## Unde găsesc sensul unui mesaj?

Rulează `luna --explain` cu codul din mesaj, de exemplu `luna --explain E0299`. Vezi [Coduri de eroare și de lint](../reference/codes.md).

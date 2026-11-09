---
title: Preguntes
order: 10
---

# Preguntes

## Què és luna?

Luna és un runtime i un toolchain de Lua 5.1 en un sol executable estàtic. `luna run` executa un script Lua. `luna build` converteix un programa en un binari estàtic que s'executa sol, sense cap altra cosa instal·lada.

## Cal instal·lar Lua primer?

No. L'executable `luna` conté Lua 5.1.5, les seves biblioteques estàndard i els mòduls de @std. `luna build` posa el mateix runtime en cada binari que fa.

## Cal un compilador de C?

No. Luna conté Clang, LLVM i LLD. Mai no executa una eina del teu sistema. `luna cc` i `luna c++` són compiladors complets integrats a `luna`.

## Puc descarregar una versió publicada?

Encara no. Luna no té versions publicades ja compilades. Compila-la a partir del codi font amb xmake i Docker, tal com descriu el README del repositori.

## Per a quins sistemes pot compilar luna?

Luna compila binaris de Linux que usen la biblioteca de C musl, per a `linux/amd64`, `linux/arm64` i `linux/rv64`. Windows, macOS i WebAssembly estan previstos, però no disponibles. Vegeu [Objectius i modes d'optimització](../reference/targets.md).

## Quant ocupa un binari?

Un programa que crida `print` ocupa 271,672 bytes amb el `-O speed` per defecte, uns 265 KiB. Aquesta versió de luna ho ha mesurat a `linux/amd64`. Amb `-O size` ocupa uns 230 KiB. Vegeu [Fer un binari més petit](../guides/size.md).

## És estable luna?

No. Luna és pre-alpha. Les ordres, les opcions i la sortida poden canviar d'una versió a una altra. Les funcions que el README marca com a fetes funcionen i tenen proves.

## Executa luna el meu codi de Lua 5.1?

Sí. Luna executa Lua 5.1.5, de manera que el codi escrit per a Lua 5.1 s'executa amb `luna run` i en els binaris. Lua 5.1 no té operadors de bits ni enters de 64 bits. [`@std.bit`] i [`@std.int64`] els proporcionen.

## Té luna un gestor de paquets?

No. `luna add` i `luna tidy` encara no estan implementats. Els mòduls propis d'un projecte són fitxers Lua del projecte. La biblioteca estàndard, @std, ja és integrada.

## On guarda luna la memòria cau?

Luna usa `LUNA_CACHE_DIR` quan està definida. Si no, usa `$XDG_CACHE_HOME/luna`, i després `$HOME/.cache/luna`. Vegeu [Variables d'entorn](../reference/environment.md).

## On trobo el significat d'un missatge?

Executa `luna --explain` amb el codi que apareix al missatge, com `luna --explain E0299`. Vegeu [Codis d'error i de lint](../reference/codes.md).

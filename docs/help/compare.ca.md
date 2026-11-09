---
title: luna i altres eines
order: 30
---

# luna i altres eines

Aquesta pàgina compara luna amb les eines que la gent sol considerar per al mateix treball. Cada secció diu què fa bé l'altra eina, quan luna és millor opció i quan no ho és.

## Lua pur i LuaRocks

Lua 5.1 pur és un intèrpret petit. LuaRocks instal·la biblioteques que d'altres han publicat. Luna executa Lua 5.1.5, de manera que el codi escrit per a Lua pur s'executa amb `luna run`. Luna afegeix els mòduls estàndard de `@std` per a fitxers, xarxes, bases de dades, text i més. També construeix binaris, i inclou un linter, un formatador i una eina de documentació.

Tria luna quan vulguis un únic executable que faci tot això, i com a resultat un binari. Tria Lua pur amb LuaRocks quan necessitis una biblioteca que només és a LuaRocks. Luna encara no té un gestor de paquets: `luna add` no està implementat.

## LuaJIT

LuaJIT implementa Lua 5.1 amb un compilador just-in-time i una interfície de funcions externes (FFI) per cridar biblioteques de C. Luna no té JIT. Executa l'intèrpret estàndard de Lua 5.1, i no té FFI.

Tria LuaJIT quan un programa passa el temps en bucles numèrics ajustats, o quan crida biblioteques de C a través de la FFI. Tria luna quan vulguis un sol binari estàtic amb la biblioteca estàndard, un compilador i les altres eines d'aquest lloc.

## Deno i Bun

Deno i Bun executen JavaScript i TypeScript. Cadascun té una biblioteca estàndard gran i un ecosistema de paquets, i cadascun pot crear un únic executable a partir d'un programa.

Tria Deno o Bun quan el teu equip escriu JavaScript o TypeScript, o quan necessites paquets de npm. Tria luna quan el teu codi és Lua, o quan vulguis un binari estàtic que no necessiti un compilador del sistema.

## Go

Go compila a binaris estàtics. Té tipus estàtics, una biblioteca estàndard gran i concurrència integrada al llenguatge.

Tria Go quan un programa necessiti tipus estàtics, o quan vulguis un ecosistema madur i un equip que ja coneix Go. Tria luna quan el codi sigui Lua, quan usuaris o operadors han de canviar els scripts sense recompilar, o quan el teu equip coneix Lua.

## Quan no usar luna

Usa una altra eina quan es compleixi una d'aquestes condicions:

- Necessites un binari per a Windows, macOS o WebAssembly. Luna encara no els compila.
- Necessites una versió estable. Luna és pre-alpha, i les seves ordres i la seva sortida poden canviar.
- Necessites una biblioteca que només existeix a LuaRocks o només amb LuaJIT.

## Vegeu també

- [Preguntes](faq.md): respostes breus sobre què és luna i què no és.
- [Objectius i modes d'optimització](../reference/targets.md): els objectius que luna compila avui.

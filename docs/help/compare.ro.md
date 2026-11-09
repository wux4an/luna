---
title: Luna și alte unelte
order: 30
---

# Luna și alte unelte

Această pagină compară luna cu uneltele pe care oamenii le iau cel mai des în calcul pentru aceeași muncă. Fiecare secțiune spune ce face bine cealaltă unealtă, când luna este alegerea mai bună și când nu este.

## Lua standard și LuaRocks

Lua 5.1 standard este un interpretor mic. LuaRocks instalează biblioteci publicate de alții. Luna rulează Lua 5.1.5, deci codul scris pentru Lua standard rulează în `luna run`. Luna adaugă modulele standard din `@std` pentru fișiere, rețele, baze de date, text și altele. De asemenea construiește binare și include un linter, un formatator și o unealtă de documentație.

Alege luna când vrei un singur executabil care face toate acestea și un binar ca rezultat. Alege Lua standard cu LuaRocks când ai nevoie de o bibliotecă pe care o are doar LuaRocks. Luna nu are încă un manager de pachete: `luna add` nu este implementat.

## LuaJIT

LuaJIT implementează Lua 5.1 cu un compilator just-in-time și cu o interfață de funcții externe (FFI) pentru apelarea bibliotecilor C. Luna nu are JIT. Rulează interpretorul standard Lua 5.1 și nu are FFI.

Alege LuaJIT când un program își petrece timpul în bucle numerice strânse sau când apelează biblioteci C prin FFI. Alege luna când vrei un singur binar static cu biblioteca standard, un compilator și celelalte unelte ale acestui site.

## Deno și Bun

Deno și Bun rulează JavaScript și TypeScript. Fiecare are o bibliotecă standard mare și un ecosistem de pachete, iar fiecare poate face un singur executabil dintr-un program.

Alege Deno sau Bun când echipa ta scrie JavaScript sau TypeScript, sau când ai nevoie de pachete din npm. Alege luna când codul tău este Lua sau când vrei un binar static care nu are nevoie de un compilator al gazdei.

## Go

Go compilează în binare statice. Are tipuri statice, o bibliotecă standard mare și concurență integrată în limbaj.

Alege Go când un program are nevoie de tipuri statice sau când vrei un ecosistem matur și o echipă care cunoaște deja Go. Alege luna când codul este Lua, când utilizatorii sau operatorii trebuie să schimbe scripturile fără o reconstruire sau când echipa ta cunoaște Lua.

## Când să nu folosești luna

Folosește altă unealtă când este adevărat unul dintre acestea:

- Ai nevoie de un binar pentru Windows, macOS sau WebAssembly. Luna nu le construiește încă.
- Ai nevoie de o versiune lansată stabilă. Luna este pre-alpha, iar comenzile și rezultatele ei se pot schimba.
- Ai nevoie de o bibliotecă ce există doar în LuaRocks sau doar cu LuaJIT.

## Vezi și

- [Întrebări](faq.md): răspunsuri scurte despre ce este luna și ce nu este.
- [Ținte și moduri de optimizare](../reference/targets.md): țintele pe care le construiește luna astăzi.

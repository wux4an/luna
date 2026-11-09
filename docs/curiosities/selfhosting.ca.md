---
title: luna es construeix a si mateix
order: 10
---

# luna es construeix a si mateix

Luna està escrit en Lua i C, i conté un compilador de C i de C++. Per tant, luna pot construir-se a si mateix. Aquesta pàgina explica com funciona la cadena, i per què luna la comprova en cada bootstrap.

## Tres generacions

El primer luna necessita un compilador, i luna no es pot compilar a si mateix abans que existeixi. Així, la cadena comença des de fora, i cada generació construeix la següent.

1. **La generació 0** es construeix en un contenidor Docker amb Alpine Linux. El contenidor construeix l'enllaçador LLD i les parts del backend que enllaça luna. Després construeix un `luna` només compilador, que no té Lua dins. Aquest és l'únic pas que fa servir un compilador que el propi luna no va construir.
2. **La generació 1** la construeix xmake. Compila tot luna, el codi Lua i els mòduls `@std`, amb la generació 0. El resultat és `./luna`, l'executable que fas servir.
3. **Les generacions 2 i 3** les construeix luna. `./luna` construeix la generació 2 a partir dels mateixos fonts, i la generació 2 construeix la generació 3.

## La comprovació de bootstrap

`xmake bootstrap` executa els passos dos i tres sense Docker i sense cap eina del teu sistema. Construeix la generació 2 a partir de `./luna`, i després la generació 3 a partir de la generació 2. Compara els dos fitxers amb els seus hashes SHA-256:

- Si són diferents, la compilació falla amb `self-hosting NOT reproducible: gen 2 != gen 3`.
- Si coincideixen, imprimeix `fixed point: gen 2 == gen 3 byte for byte`. Després executa les proves ràpides amb la generació 3, de manera que les proves comproven el compilador que ha produït la cadena.

El nom *punt fix* ve de les matemàtiques. Un compilador està en un punt fix quan compilar-se a si mateix dona de nou el mateix compilador.

## Per què importa la comprovació

Si el compilador tingués un error que canviés la seva pròpia sortida, la generació 2 i la generació 3 serien diferents, i la comprovació ho detectaria. Quan coincideixen, la cadena demostra dues coses. Luna es pot construir a si mateix sense res de fora, i la seva sortida depèn només dels seus fonts i de les seves opcions.

## L'alternativa

Luna podria distribuir un compilador ja compilat i construir a partir d'ell. Seria més ràpid, però el primer compilador seria un fitxer que ningú no pot comprovar. En lloc d'això, luna construeix la generació 0 a partir de codi font fixat, de manera que cada versió de la cadena és una que pots tornar a construir.

Vegeu també: [Un compilador de C a dins](compiler.md) per al que conté el compilador, i [Un sol binari](../concepts/binary.md) per a per què el binari és gran.

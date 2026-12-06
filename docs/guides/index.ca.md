---
title: Guies pràctiques
order: 40
---

# Guies pràctiques

Cada guia respon a una pregunta. Troba l'objectiu que tens i llegeix la seva guia. Els exemples que s'executen es proven, així que mostren què fa luna avui.

## Eines

- [Reinicia a cada desat](watch.md): executa un script o les proves de nou quan canvia un fitxer.
- [Organitza i filtra les proves](tests.md): posa nom als fitxers, agrupa les proves i executa'n algunes.
- [Mesura el codi](bench.md): mesura quant triga una funció.
- [Veure com encaixen els mòduls](graph.md): un arbre, una imatge o un mapa de mides dels mòduls del programa, amb `luna graph`.
- [Configura el linter](lint.md): troba problemes, canvia'n els nivells i corregeix-los.
- [Dona format al codi](format.md): manté el disseny del codi igual a tots els fitxers.
- [Documenta el teu codi](document.md): escriu comentaris de documentació i compila el lloc.
- [Configura un projecte](config.md): defineix l'entrada, la sortida, els objectius i les proves a `Luna.toml`.
- [Executa les tasques d'un projecte](project-tasks.md): posa nom als treballs a `Luna.toml` i executa'ls amb `luna task`.
- [Fer servir biblioteques d'altres](dependencies.md): afegeix biblioteques git amb `luna add` i mantén-los fidels amb `luna tidy`.
- [Fer servir luna dins de LÖVE, Cuberite i altres motors](bridge.md): arriba a `@std` des del Lua d'un motor, amb `luna bridge`.

## Compilació

- [Compila per a una altra CPU](cross.md): fes un binari per a un altre objectiu.
- [Fes un binari més petit](size.md): tria l'optimització i mantén el binari petit.
- [Incorpora fitxers dins del binari](embed.md): incrusta els fitxers que llegeix el programa.
- [Compila C amb luna cc](native.md): compila programes C amb el compilador dins de luna.
- [Executa codi abans de la compilació](build-script.md): genera mòduls, compila C i descarrega fonts amb `build.lua`.

## Programes

- [Llegeix, escriu i vigila fitxers](files.md): treballa amb fitxers, directoris i camins.
- [Llegeix fitxers de configuració](settings.md): llegeix TOML, YAML, JSON, `.env` i variables d'entorn.
- [Escriu una aplicació de línia d'ordres](commands.md): analitza opcions, arguments i subordres.
- [Serveix HTTP](server.md): rutes, middleware i respostes.
- [Crida una API HTTP](client.md): envia peticions i llegeix les respostes.
- [Fes servir una base de dades](database.md): SQLite, transaccions i migracions.
- [Executa coses al mateix temps](tasks.md): tasques, grups, canals i límit de temps.
- [Executa altres programes](processes.md): inicia processos i llegeix la seva sortida.
- [Analitza text](parsing.md): patrons, expressions regulars, analitzadors i CSV.
- [Treballa amb dates i zones horàries](dates.md): analitza, formata i converteix temps.
- [Calcula el hash de contrasenyes i xifra dades](secrets.md): contrasenyes, hashes, claus i valors aleatoris.
- [Tradueix un programa](translate.md): missatges en diversos idiomes, amb plurals.
- [Renderitza text i HTML](templates.md): plantilles amb valors, i HTML segur d'escriure.

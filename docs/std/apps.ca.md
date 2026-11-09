---
title: Construir programes
order: 110
---

# Construir programes

Aquests mòduls ajuden a construir programes complets: les seves línies de comandes, la seva sortida, les seves traduccions, les seves proves, els seus punts de referència i els seus fitxers.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.cli`] | Programes de línia de comandes amb opcions, comandes, ajuda i preguntes. |
| [`@std.log`] | Registres amb nivells i camps, com a text o JSON. |
| [`@std.color`] | Colors i estils per a la sortida del terminal. |
| [`@std.tty`] | Terminals: el cursor, la mida de la pantalla i les tecles que prem una persona. |
| [`@std.i18n`] | Missatges traduïts, amb les formes plurals de cada idioma. |
| [`@std.test`] | Proves amb grups, casos, instantànies, espies i temps fictici. |
| [`@std.bench`] | Punts de referència que informen del temps i de la velocitat de cada funció. |
| [`@std.embed`] | Fitxers que `luna build` posa dins d'un binari. |
| [`@std.cc`] | Executar els compiladors de C i C++ de luna des d'un script sota `luna run`. |

## Vegeu també

- [Escriure una aplicació de línia de comandes](../guides/commands.md): `@std.cli` a la pràctica.
- [Organitzar i filtrar proves](../guides/tests.md): `@std.test` a la pràctica.
- [Traduir un programa](../guides/translate.md): `@std.i18n` a la pràctica.

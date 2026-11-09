---
title: Fes un binari més petit
order: 90
---

# Fes un binari més petit

Un binari conté el runtime de Lua, els mòduls que carrega el programa i els mòduls de `@std` que necessita. Aquesta guia mostra com fer el binari més petit, i què el fa més gros.

## Optimitza per a la mida

Passa `-O size` a `luna build`. Optimitza el codi C per a la mida i elimina el codi que el binari no fa servir:

```sh
luna build app.lua -O size
```

El valor per defecte, `-O speed`, fa un binari que s'executa més ràpid i és una mica més gros. `-O debug` ho conserva tot, i és el més gran. Vegeu [Objectius i modes d'optimització](../reference/targets.md).

## Compara les mides

Aquestes mides provenen d'aquesta versió de luna, compilada per a `linux/amd64`. Un programa que imprimeix una línia, i programes que necessiten un mòdul de `@std`:

| Programa | `-O speed` | `-O size` |
|---|---|---|
| `print("hello")` | 271,672 bytes | 234,712 bytes |
| necessita `@std.json` | 308,312 bytes | 266,296 bytes |
| necessita `@std.markdown` | 783,672 bytes | 694,808 bytes |
| necessita `@std.regex` | 973,240 bytes | 796,856 bytes |

Les mides canvien entre versions de luna. Mesura el teu propi programa amb `ls -l` després de cada compilació.

## Necessita només el que uses

Luna enllaça un mòdul estàndard només quan el programa el necessita amb un nom literal, com `require("@std.regex")`. Un mòdul que el programa mai no necessita no afegeix res al binari. Un mòdul amb una biblioteca gran, com [`@std.regex`] o [`@std.markdown`], n'afegeix més. Si només necessites una funció, considera un mòdul amb menys codi.

## Manté fora la informació de depuració

`-O speed` i `-O size` eliminen els símbols i les funcions no usades. Els números de línia del codi Lua es mantenen, així que un traceback encara nomena les línies. Fes servir `-O debug` només quan necessitis la informació de depuració del codi C.

## Què pot sortir malament

- `-O size` no fa un binari més ràpid. Fes servir `-O speed` quan el programa fa molta feina, i mesura tots dos.
- Un mòdul que el programa necessita a través d'una variable no el troba `luna build`, així que no s'enllaça. Fes servir un nom literal a `require`.

## Vegeu també

- [Objectius i modes d'optimització](../reference/targets.md): què canvia cada mode.
- [Incorpora fitxers dins del binari](embed.md): els fitxers que van dins d'un binari.

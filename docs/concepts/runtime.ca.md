---
title: Executar i compilar
order: 20
---

# Executar i compilar

`luna run` i un binari de `luna build` executen el teu programa sobre el mateix runtime de Lua 5.1. El runtime és un sol fitxer de C, `src/runtime/runtime.c`, que fan servir els dos camins. Omple `arg`, imprimeix un traçat quan el programa falla i fixa el codi de sortida, com ho fa el programa estàndard `lua`. Com que els dos camins el comparteixen, un programa es comporta igual en cadascun.

El que canvia és d'on venen els mòduls, i com són els errors.

- **`luna run`** troba els mòduls al disc, a la carpeta de l'script i a la seva carpeta `lib/`. També mostra els codis d'error de luna i la línia del codi, tal com ho mostra [El teu primer programa](../start/hello.md).
- **Un binari** té els mòduls a dins. Mai no llegeix un mòdul del disc. Imprimeix el missatge de Lua i el traçat, sense el marc de codi de luna. Un programa que falla de les dues maneres mostra:

  ```text
  luna run:  error[E0204]: attempt to call field 'raed' (a nil value)
  binary:    typo: typo.lua:2: attempt to call field 'raed' (a nil value)
  ```

## Què fa luna build

`luna build` fa el binari en aquests passos:

1. Compila l'script a bytecode de Lua, dins de luna.
2. Troba les crides a `require` al bytecode, no al text. Un comentari o una cadena no poden afegir un mòdul. Segueix cada mòdul de la mateixa manera, de manera que hi entra cada mòdul que el programa necessita.
3. Compila la VM de Lua i el runtime per a l'objectiu, una sola vegada. Guarda el resultat en una memòria cau. La memòria cau és `LUNA_CACHE_DIR`, o `$XDG_CACHE_HOME/luna`, o `~/.cache/luna`.
4. Escriu un fitxer de C que conté el bytecode i una taula de mòduls. El fitxer de C no té codi propi.
5. Enllaça el runtime de la memòria cau, el fitxer de C i els mòduls natius `@std` que fa servir el programa.

El binari s'inicia sense analitzar el codi font. El seu bytecode ja està a punt per executar-se.

## Per què el binari és petit

Un binari conté la VM, el runtime, el bytecode i només els mòduls de `@std` que el programa necessita. La biblioteca de C s'enllaça de manera estàtica, de manera que el binari no necessita cap intèrpret ni cap biblioteca compartida. El mateix projecte dona aquestes mides:

| Mode | Mida en bytes | Usa-ho quan |
|---|---|---|
| `-O speed` (el per defecte) | 272,152 | vols el codi més ràpid |
| `-O size` | 235,192 | distribueixes per una connexió lenta |
| `-O debug` | 1,174,992 | depures el propi binari |

Les mides provenen d'un projecte amb un `print` i un mòdul. Un programa que fa servir més mòduls de `@std` és més gran. L'informe de compilació llista els mòduls que inclou.

## El compromís

Luna podria copiar el codi font dins del binari i analitzar-lo en iniciar-se, com fan moltes eines. En canvi, el compila, de manera que l'inici fa menys feina i el binari mai depèn que un fitxer de codi font estigui present. El cost és que la compilació necessita luna. El binari sol és suficient per executar el programa.

Vegeu també: [Projectes i arrels](roots.md) per a com es troben els mòduls, i [Objectius](targets.md) per a les plataformes.

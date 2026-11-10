---
title: Projectes i arrels
order: 30
---

# Projectes i arrels

Un projecte és un directori amb un fitxer `Luna.toml`. La seva arrel és el directori més proper amb aquest fitxer, cercant cap amunt des del directori del punt d'entrada. Si no hi ha cap fitxer així per sobre del punt d'entrada, l'arrel és el mateix directori del punt d'entrada.

L'arrel decideix tres coses: on busca luna els teus mòduls, quins ajustos s'apliquen i com apareixen els noms de fitxer en els missatges.

## Trobar l'arrel

Luna troba l'arrel a partir del punt d'entrada, no del directori de treball. Així, `luna run` dona el mateix resultat des de l'arrel del projecte i des de qualsevol directori que hi hagi dins. En un projecte creat amb `luna init`, el punt d'entrada és `src/main.lua`. Aquí hi ha un error a `src/greet.lua`, des de l'arrel:

```sh
luna run
```

```text
error[E0299]: no name given
  --> src/greet.lua:4
   |
 4 |   error("no name given")
   |   ^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: `luna --explain E0299`
stack traceback:
	[C]: in function 'error'
	src/greet.lua:4: in function 'hello'
	src/main.lua:2: in main chunk
```

Executa-ho des de `src` amb `cd src && luna run`, i el missatge esmenta el mateix fitxer: `src/greet.lua:4`.

## Trobar els mòduls

`luna run` busca un mòdul en dos llocs: el directori del punt d'entrada i el seu directori `lib/`. Un nom amb un punt és un camí de directoris, de manera que `require("util.text")` carrega `util/text.lua`. Els camins de cerca surten del punt d'entrada, no del teu directori de treball.

`luna test` afegeix el directori del punt d'entrada al camí de cerca de cada fitxer de prova. Per això, una prova a `tests/` pot fer `require("greet")` i carregar `src/greet.lua`.

## Per què els noms de fitxer són relatius a l'arrel

Un missatge esmenta un fitxer com `src/greet.lua`, relatiu a l'arrel, i no com un camí absolut. Dues coses en depenen:

- El mateix text d'error apareix des de qualsevol directori. El teu editor, el terminal i una tasca d'integració contínua veuen el mateix missatge.
- `luna build` escriu els noms de fitxer dins del binari. Com que els noms són relatius a l'arrel, dues còpies d'un mateix projecte en directoris diferents donen els mateixos bytes. [Un sol binari](binary.md) explica per què això importa.

L'alternativa és el camí complet que dona el sistema operatiu. És més exacte, però canvia segons el directori on viu el projecte.

## Ajustos

Luna llegeix els ajustos del `Luna.toml` de l'arrel. Cada secció d'aquest fitxer té la seva entrada a la [referència](../reference/toml.md).

Vegeu també: [El teu primer projecte](../start/project.md) per als fitxers que escriu `luna init`.

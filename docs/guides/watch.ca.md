---
title: Reinicia a cada desat
order: 10
---

# Reinicia a cada desat

`luna run --watch` reinicia un script quan canvia un fitxer que el script ha carregat. `luna test --watch` executa de nou els fitxers de prova afectats de la mateixa manera. Fes-les servir mentre canvies codi, perquè la sortida coincideixi sempre amb els fitxers del disc.

## Reinicia un script

Inicia el script amb `--watch`:

```sh
luna run --watch app.lua
```

Luna executa el script i després espera. Quan desa un fitxer que el script ha carregat, luna el torna a executar. Prem `Ctrl-C` per aturar el vigilant. Així es veu una sessió després d'un desat que canvia `app.lua`:

```text
tick
── exited with code 0 · watching 1 file ──
── restarting: app.lua changed ──
tock
── exited with code 0 · watching 1 file ──
```

Si el script falla, luna imprimeix l'error i continua vigilant. Desa la correcció, i luna torna a executar el script.

## Executa l'entrada del projecte

En un projecte, omet el fitxer. Luna executa l'entrada de `[build] entry`, que és `src/main.lua` per defecte:

```sh
luna run --watch
```

Luna també reinicia el script quan canvia `Luna.toml`.

## Neteja la pantalla abans de cada execució

Afegeix `--clear` perquè cada execució comenci amb una pantalla buida:

```sh
luna run --watch --clear
```

## Executa les proves a cada desat

`luna test --watch` executa els fitxers de prova una vegada. Després, torna a executar només els fitxers de prova que carreguen un fitxer canviat, i els fitxers de prova que s'afegeixen:

```sh
luna test --watch
```

Afegeix `--clear` de la mateixa manera: `luna test --watch --clear`.

## Què pot sortir malament

- Un canvi en un fitxer que el script no carrega no el reinicia. Luna vigila els mòduls Lua que el script carrega amb `require`, i els fitxers que llegeix [`@std.embed`]. Un fitxer que el script obre amb [`@std.fs`] no es vigila.
- Un fitxer de prova que no carrega un fitxer canviat no torna a executar-se.

## Vegeu també

- [Organitza i filtra les proves](tests.md): les opcions de `luna test`.
- [Llegeix, escriu i vigila fitxers](files.md): vigilar un directori des del teu propi codi.

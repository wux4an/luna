---
title: Fitxers i sistema
order: 10
---

# Fitxers i sistema

Aquests mòduls treballen amb les rutes, els fitxers, l'entorn i els processos de la màquina. Són els primers que necessita un programa: la majoria d'eines de línia de comandes els usen tots.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.path`] | Uneix, parteix i neteja rutes com a text. No llegeix el disc. |
| [`@std.fs`] | Llegeix, escriu, llista, copia i vigila fitxers i directoris. |
| [`@std.env`] | Llegeix i defineix variables d'entorn, i troba els directoris de l'usuari, de la memòria cau, de la configuració i els temporals. |
| [`@std.process`] | Executa altres programes, llegeix la seva sortida i parla amb ells mentre s'executen. |
| [`@std.time`] | L'hora actual, el rellotge monotònic, les durades i la pausa. |
| [`@std.signal`] | Gestiona els senyals que envia el sistema, com `INT` de Ctrl-C. |
| [`@std.tty`] | Terminals: colors, el cursor, la mida de la pantalla i les tecles que prem una persona. |

Cada funció que pot fallar retorna `nil`, un missatge i un codi. [`fs.exists`] segueix els enllaços, així que és fals per a un enllaç trencat.

## Vegeu també

- [Llegir, escriure i vigilar fitxers](../guides/files.md): fitxers a la pràctica.
- [Executar altres programes](../guides/processes.md): processos a la pràctica.
- [Reiniciar a cada desada](../guides/watch.md): el vigilant de `luna run --watch`.

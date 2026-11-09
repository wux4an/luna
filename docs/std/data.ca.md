---
title: Taules i iteració
order: 40
---

# Taules i iteració

Aquests mòduls treballen amb els valors que guarda un programa: taules, seqüències, iteradors, nombres i identificadors.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.tablex`] | Ajudants per a taules: copiar, fusionar, filtrar, buscar, comptar i comparar. |
| [`@std.iter`] | Iteradors sobre rangs, cadenes, taules i llistes, i les seves cadenes. |
| [`@std.collections`] | Mapes ordenats, conjunts, cues, piles, comptadors i una memòria cau LRU. |
| [`@std.class`] | Classes amb herència, i comprovacions de la classe d'un objecte. |
| [`@std.math`] | Matemàtiques més enllà de la biblioteca math de Lua: limitar, interpolar i funcions d'enters. |
| [`@std.random`] | Nombres aleatoris: un generador amb llavor per a proves, i un de segur per a secrets. |
| [`@std.uuid`] | UUID, ULID i identificadors ordenats pel temps. |

Feu servir [`tablex.copy`] per copiar primer una taula, de manera que una funció canviï la seva pròpia còpia i no la taula de qui l'ha cridada.

## Vegeu també

- [Organitzar i filtrar proves](../guides/tests.md): taules de casos en proves.
- [Xifrar contrasenyes i xifrar dades](../guides/secrets.md): valors aleatoris que un atacant no pot endevinar.

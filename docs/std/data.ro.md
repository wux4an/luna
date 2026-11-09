---
title: Tabele și iterare
order: 40
---

# Tabele și iterare

Aceste module lucrează cu valorile pe care le ține un program: tabele, secvențe, iteratori, numere și identificatori.

| Modul | Pentru ce este |
|---|---|
| [`@std.tablex`] | Ajutoare pentru tabele: copiere, îmbinare, filtrare, căutare, numărare și comparare. |
| [`@std.iter`] | Iteratori peste intervale, șiruri, tabele și liste, și lanțurile lor. |
| [`@std.collections`] | Hărți ordonate, mulțimi, cozi, heap-uri, contoare și un cache LRU. |
| [`@std.class`] | Clase cu moștenire și verificări ale clasei unui obiect. |
| [`@std.math`] | Matematică dincolo de biblioteca math a lui Lua: limitare, interpolare și funcții pe întregi. |
| [`@std.random`] | Numere aleatoare: un generator cu sămânță pentru teste și unul sigur pentru secrete. |
| [`@std.uuid`] | UUID-uri, ULID-uri și identificatori ordonați după timp. |

Folosește întâi [`tablex.copy`] ca să copiezi un tabel, astfel încât o funcție să schimbe propria copie, nu tabelul apelantului.

## Vezi și

- [Organizează și filtrează testele](../guides/tests.md): tabele de cazuri în teste.
- [Hash-uiește parole și criptează date](../guides/secrets.md): valori aleatoare pe care un atacator nu le poate ghici.

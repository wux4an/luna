---
title: Concurență
order: 60
---

# Concurență

Aceste module rulează lucrul în același timp. Luna are o singură buclă de evenimente. O sarcină așteaptă bucla, iar bucla rulează celelalte sarcini cât el așteaptă.

| Modul | Pentru ce este |
|---|---|
| [`@std.async`] | Sarcini, grupuri, canale, limite de timp, semafoare și anulare. |
| [`@std.signal`] | Handlere pentru semnalele pe care sistemul le trimite unui program. |

O așteptare are loc doar la un apel care așteaptă, precum [`async.sleep`] sau `task:wait`. O buclă care nu așteaptă nu lasă alte sarcini să ruleze.

## Vezi și

- [Rulează lucruri în același timp](../guides/tasks.md): sarcinile în practică.
- [Rulează alte programe](../guides/processes.md): așteptarea programelor.

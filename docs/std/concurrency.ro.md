---
title: Concurență
order: 60
---

# Concurență

Aceste module rulează lucrul în același timp. Luna are o singură buclă de evenimente. Un task așteaptă bucla, iar bucla rulează celelalte taskuri cât el așteaptă.

| Modul | Pentru ce este |
|---|---|
| [`@std.async`] | Taskuri, grupuri, canale, limite de timp, semafoare și anulare. |
| [`@std.signal`] | Handlere pentru semnalele pe care sistemul le trimite unui program. |

O așteptare are loc doar la un apel care așteaptă, precum [`async.sleep`] sau `task:wait`. O buclă care nu așteaptă nu lasă alte taskuri să ruleze.

## Vezi și

- [Rulează lucruri în același timp](../guides/tasks.md): taskurile în practică.
- [Rulează alte programe](../guides/processes.md): așteptarea programelor.

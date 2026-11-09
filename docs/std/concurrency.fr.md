---
title: Concurrence
order: 60
---

# Concurrence

Ces modules font tourner du travail en même temps. Luna a une seule boucle d'événements. Une tâche attend la boucle, et la boucle fait tourner les autres tâches pendant qu'elle attend.

| Module | À quoi il sert |
|---|---|
| [`@std.async`] | Tâches, groupes, canaux, délais, sémaphores et annulation. |
| [`@std.signal`] | Gestionnaires des signaux que le système envoie à un programme. |

Une attente n'a lieu qu'à un appel qui attend, comme [`async.sleep`] ou `task:wait`. Une boucle qui n'attend pas ne laisse pas tourner les autres tâches.

## Voir aussi

- [Faire tourner des tâches en même temps](../guides/tasks.md) : les tâches en pratique.
- [Lancer d'autres programmes](../guides/processes.md) : attendre des programmes.

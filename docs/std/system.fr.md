---
title: Fichiers et système
order: 10
---

# Fichiers et système

Ces modules travaillent avec les chemins, les fichiers, l'environnement et les processus de la machine. Ce sont ceux dont un programme a besoin en premier : la plupart des outils en ligne de commande les utilisent tous.

| Module | À quoi il sert |
|---|---|
| [`@std.path`] | Joint, découpe et nettoie les chemins comme du texte. Il ne lit pas le disque. |
| [`@std.fs`] | Lit, écrit, liste, copie et surveille des fichiers et des dossiers. |
| [`@std.env`] | Lit et définit les variables d'environnement, et trouve les dossiers personnel, de cache, de configuration et temporaire. |
| [`@std.process`] | Lance d'autres programmes, lit leur sortie et leur parle pendant qu'ils tournent. |
| [`@std.time`] | L'heure actuelle, l'horloge monotone, les durées et l'attente. |
| [`@std.signal`] | Gère les signaux que le système envoie, comme `INT` avec Ctrl-C. |
| [`@std.tty`] | Terminaux : couleurs, curseur, taille de l'écran et touches qu'une personne appuie. |

Chaque fonction qui peut échouer renvoie `nil`, un message et un code. [`fs.exists`] suit les liens, donc elle renvoie faux pour un lien cassé.

## Voir aussi

- [Lire, écrire et surveiller des fichiers](../guides/files.md) : les fichiers en pratique.
- [Lancer d'autres programmes](../guides/processes.md) : les processus en pratique.
- [Redémarrer à chaque enregistrement](../guides/watch.md) : le surveillant de `luna run --watch`.

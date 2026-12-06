---
title: Guides pratiques
order: 40
---

# Guides pratiques

Chaque guide répond à une seule question. Trouvez le but que vous avez, puis lisez son guide. Les exemples qui s'exécutent sont testés, donc ils montrent ce que luna fait aujourd'hui.

## Outillage

- [Relancer à chaque sauvegarde](watch.md) : lancer de nouveau un script ou les tests quand un fichier change.
- [Organiser et filtrer les tests](tests.md) : nommer les fichiers, regrouper les tests et en lancer certains.
- [Mesurer le code](bench.md) : mesurer le temps que prend une fonction.
- [Voir comment les modules s'assemblent](graph.md) : un arbre, une image ou une carte des tailles des modules du programme, avec `luna graph`.
- [Configurer le linter](lint.md) : trouver les problèmes, changer leurs niveaux et les corriger.
- [Formater le code](format.md) : garder la même mise en page dans tous les fichiers.
- [Documenter votre code](document.md) : écrire les commentaires de documentation et compiler le site.
- [Configurer un projet](config.md) : régler l'entrée, la sortie, les cibles et les tests dans `Luna.toml`.
- [Lancer les tâches d'un projet](project-tasks.md) : nommer les travaux dans `Luna.toml` et les lancer avec `luna task`.
- [Utiliser les bibliothèques des autres](dependencies.md) : ajoutez des bibliothèques git avec `luna add`, gardez-les fidèles avec `luna tidy`.
- [Utiliser luna dans LÖVE, Cuberite et d'autres moteurs](bridge.md): atteignez `@std` depuis le Lua d'un moteur, avec `luna bridge`.

## Compilation

- [Compiler pour un autre processeur](cross.md) : produire un binaire pour une autre cible.
- [Réduire la taille d'un binaire](size.md) : choisir l'optimisation et garder le binaire petit.
- [Embarquer des fichiers dans le binaire](embed.md) : inclure les fichiers que le programme lit.
- [Compiler du C avec luna cc](native.md) : compiler des programmes C avec le compilateur intégré à luna.
- [Exécuter du code avant la compilation](build-script.md) : génère des modules, compile du C et télécharge des sources avec `build.lua`.

## Programmes

- [Lire, écrire et surveiller des fichiers](files.md) : travailler avec les fichiers, les dossiers et les chemins.
- [Lire les fichiers de configuration](settings.md) : lire TOML, YAML, JSON, `.env` et les variables d'environnement.
- [Écrire une application en ligne de commande](commands.md) : analyser les options, les arguments et les sous-commandes.
- [Servir du HTTP](server.md) : routes, middleware et réponses.
- [Appeler une API HTTP](client.md) : envoyer des requêtes et lire les réponses.
- [Utiliser une base de données](database.md) : SQLite, transactions et migrations.
- [Exécuter des tâches en même temps](tasks.md) : tâches, groupes, canaux et délais.
- [Lancer d'autres programmes](processes.md) : démarrer des processus et lire leur sortie.
- [Analyser du texte](parsing.md) : motifs, expressions régulières, analyseurs et CSV.
- [Travailler avec les dates et les fuseaux horaires](dates.md) : analyser, formater et convertir des heures.
- [Hacher des mots de passe et chiffrer des données](secrets.md) : mots de passe, empreintes, clés et valeurs aléatoires.
- [Traduire un programme](translate.md) : messages en plusieurs langues, avec les pluriels.
- [Afficher du texte et du HTML](templates.md) : gabarits avec des valeurs, et HTML sûr à écrire.

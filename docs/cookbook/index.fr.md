---
title: Livre de recettes
order: 70
---

# Livre de recettes

Chaque recette résout un problème en dix à trente lignes environ. Le code s'exécute tel quel, et sa sortie s'affiche dessous.

- [Lire un fichier JSON dans une table](readjson.md) : décoder le JSON et vérifier le résultat.
- [Lire les options et les arguments](args.md) : analyser les options sans afficher l'aide à cause d'un mauvais argument.
- [Réessayer un appel avec une attente croissante](retry.md) : attendre plus longtemps après chaque échec.
- [Lire les dernières lignes d'un fichier](tail.md) : ne garder en mémoire que les lignes utiles.
- [Servir un dossier de fichiers](static.md) : répondre aux requêtes de fichiers avec un middleware.
- [Insérer une ligne ou la mettre à jour](upsert.md) : écrire une ligne en une seule instruction.
- [Exécuter du travail sur plusieurs threads](workers.md) : exécuter des fonctions dans des threads et recueillir les résultats.
- [Calculer le hachage d'un gros fichier par morceaux](hashfile.md) : lire et hacher un fichier de taille quelconque.
- [Convertir un CSV en JSON](csvjson.md) : transformer des lignes avec un en-tête en objets JSON.
- [Extraire une archive zip en toute sécurité](unzip.md) : extraire une archive dans un dossier vide.
- [S'arrêter proprement avec Ctrl-C](shutdown.md) : terminer une boucle sur un signal et fermer ce qui est ouvert.
- [Limiter la fréquence d'un appel](ratelimit.md) : autoriser de courtes rafales et un rythme régulier.

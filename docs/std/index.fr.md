---
title: La bibliothèque standard
order: 60
---

# La bibliothèque standard

La bibliothèque standard, `@std`, compte 60 modules. Chaque module se charge avec `require("@std.<name>")`, et `std.<name>` fonctionne aussi. Les modules sont regroupés par sujet dans les pages de cette section. Chaque module est documenté avec chaque fonction, et chaque exemple de sa documentation est testé.

| Module | À quoi il sert |
|---|---|
| [`@std.archive`] | Lire, écrire et extraire des archives `tar` et `zip`, sans qu'une archive hostile sorte de son dossier. |
| [`@std.async`] | Tâches, groupes, canaux, délais et annulation, sur une seule boucle d'événements. |
| [`@std.bench`] | Benchmarks qui donnent le temps et le débit de chaque fonction. |
| [`@std.bit`] | Opérations sur les bits des entiers. |
| [`@std.bytes`] | Données binaires dans des chaînes : construire, lire et découper des octets. |
| [`@std.cc`] | Lancer les compilateurs C et C++ de luna depuis un script sous `luna run`. |
| [`@std.class`] | Classes avec héritage, et vérifications de la classe d'un objet. |
| [`@std.cli`] | Programmes en ligne de commande avec options, commandes, aide et invites. |
| [`@std.collections`] | Tables associatives ordonnées, ensembles, files, tas, compteurs et un cache LRU. |
| [`@std.color`] | Couleurs et styles pour la sortie du terminal, avec palettes et dégradés. |
| [`@std.compress`] | Compression gzip, zlib, deflate, brotli et zstd. |
| [`@std.crypto`] | Empreintes, clés, signatures, chiffrement et dérivation de clés. |
| [`@std.csv`] | Lignes et enregistrements CSV, avec en-têtes. |
| [`@std.datetime`] | Dates, heures et fuseaux horaires de la base IANA. |
| [`@std.dotenv`] | Fichiers `.env` de lignes `NAME=value`. |
| [`@std.embed`] | Fichiers que `luna build` place dans un binaire. |
| [`@std.encoding`] | Base64, base32, base58, hexadécimal, pourcentage et autres encodages d'octets. |
| [`@std.env`] | Variables d'environnement, dossier courant et dossiers habituels d'un utilisateur. |
| [`@std.fmt`] | Formater pour les personnes les nombres, les tailles, les tableaux et les formes du pluriel. |
| [`@std.fs`] | Lire, écrire, lister et surveiller des fichiers et des dossiers. |
| [`@std.hash`] | Hachages rapides comme CRC-32, xxHash et FNV, pour les tables et les sommes de contrôle. |
| [`@std.html`] | Analyse du HTML comme le ferait un navigateur, et échappement du texte. |
| [`@std.http`] | Codes de statut HTTP, erreurs et en-têtes. |
| [`@std.i18n`] | Messages traduits, avec les formes du pluriel de chaque langue. |
| [`@std.ini`] | Fichiers INI, avec leurs sections et leurs clés. |
| [`@std.int64`] | Entiers 64 bits, qu'un nombre Lua ne peut pas contenir exactement. |
| [`@std.iter`] | Itérateurs sur des intervalles, des chaînes, des tables et des listes. |
| [`@std.json`] | JSON, avec JSON Lines et des entiers exacts. |
| [`@std.log`] | Journaux avec niveaux et champs, en texte ou en JSON. |
| [`@std.markdown`] | Markdown comme arbre syntaxique ou comme HTML, avec un bloc de métadonnées. |
| [`@std.math`] | Mathématiques au-delà de la bibliothèque math de Lua : bornage, interpolation et fonctions entières. |
| [`@std.mime`] | Le type MIME d'un nom de fichier, et les extensions d'un type. |
| [`@std.net`] | Sockets TCP et Unix, UDP, DNS et adresses IP. |
| [`@std.password`] | Hachage de mots de passe avec Argon2id, et vérification de hachages bcrypt. |
| [`@std.path`] | Joindre, découper et nettoyer des chemins comme du texte, sans toucher au disque. |
| [`@std.pattern`] | Motifs glob de noms de fichiers comme `*.lua` et `**`. |
| [`@std.peg`] | Analyseurs construits à partir de règles, avec LPeg. |
| [`@std.process`] | Lancer d'autres programmes, lire leur sortie et leur parler pendant qu'ils tournent. |
| [`@std.random`] | Nombres aléatoires : un générateur initialisé pour les tests, et un générateur sûr pour les secrets. |
| [`@std.regex`] | Expressions régulières avec PCRE2 et son JIT. |
| [`@std.schema`] | Vérifie qu'une valeur a la forme qu'une description donne. |
| [`@std.semver`] | Versions sémantiques : analyser, comparer et trouver les intervalles correspondants. |
| [`@std.serialize`] | Valeurs Lua comme code source Lua, et dans l'autre sens, dans un ordre déterministe. |
| [`@std.shlex`] | Découper et joindre des lignes de commande comme les lit un shell. |
| [`@std.signal`] | Gestionnaires des signaux que le système envoie à un programme, comme Ctrl-C. |
| [`@std.sql`] | Tables déclarées en Lua, requêtes, relations, transactions et migrations. |
| [`@std.sqlite`] | Une base SQLite, avec des valeurs par défaut sûres. |
| [`@std.tablex`] | Outils pour les tables : copier, fusionner, filtrer, chercher et comparer. |
| [`@std.template`] | Modèles de texte et de HTML, avec une sortie échappée. |
| [`@std.test`] | Tests avec groupes, cas en tableau, instantanés, espions et temps factice. |
| [`@std.text`] | Couper les espaces, découper, compléter, couper en lignes et changer la casse du texte. |
| [`@std.time`] | L'heure actuelle, l'horloge monotone, les durées et l'attente. |
| [`@std.tls`] | Connexions et serveurs TLS, avec certificats. |
| [`@std.toml`] | Documents TOML, tels qu'utilisés pour la configuration. |
| [`@std.tty`] | Terminaux : couleurs, curseur, taille de l'écran et touches. |
| [`@std.url`] | URL analysées comme le fait le standard WHATWG, et chaînes de requête. |
| [`@std.utf8`] | Texte UTF-8 : caractères, longueurs, casse, normalisation et largeur. |
| [`@std.uuid`] | UUID, ULID et identifiants ordonnés dans le temps. |
| [`@std.xml`] | Documents XML : analyser, écrire et trouver des éléments. |
| [`@std.yaml`] | Documents YAML, avec le schéma de base YAML 1.2. |

## Quel module me faut-il ?

- Pour lire ou écrire un fichier de configuration : [`@std.toml`], [`@std.yaml`], [`@std.json`], [`@std.ini`] ou [`@std.dotenv`]. Voir [Lire des fichiers de configuration](../guides/settings.md).
- Pour travailler avec des fichiers et des dossiers : [`@std.fs`] et [`@std.path`].
- Pour lancer un autre programme : [`@std.process`].
- Pour créer un programme en ligne de commande : [`@std.cli`].
- Pour servir ou appeler du HTTP : [`@std.http.server`] et [`@std.http.client`].
- Pour stocker des données dans une base : [`@std.sqlite`] ou [`@std.sql`].
- Pour hacher un mot de passe : [`@std.password`]. Pour chiffrer ou signer des données : [`@std.crypto`].
- Pour faire tourner du travail en même temps : [`@std.async`].
- Pour trouver du texte : [`@std.regex`] pour les expressions régulières, ou [`@std.pattern`] pour les noms de fichiers.
- Pour travailler avec les dates et les fuseaux horaires : [`@std.datetime`].
- Pour écrire des tests : [`@std.test`]. Pour mesurer la vitesse : [`@std.bench`].

## Voir aussi

- [Guides pratiques](../guides/index.md) : des tâches qui utilisent plusieurs modules ensemble.
- [Référence](../reference/index.md) : les options, les réglages et les codes de luna.

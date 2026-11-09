---
title: Formats de données
order: 20
---

# Formats de données

Ces modules lisent et écrivent les formats que les programmes échangent et stockent. Chacun lit un texte vers des valeurs Lua, et écrit des valeurs Lua vers le texte.

| Module | À quoi il sert |
|---|---|
| [`@std.json`] | JSON, avec JSON Lines et des entiers exacts. |
| [`@std.toml`] | Documents TOML, tels qu'utilisés pour les fichiers de configuration. |
| [`@std.yaml`] | Documents YAML, avec le schéma de base YAML 1.2. |
| [`@std.xml`] | Documents XML : les analyser, les écrire et trouver des éléments. |
| [`@std.ini`] | Fichiers INI, avec leurs sections et leurs clés. |
| [`@std.csv`] | Lignes et enregistrements CSV, avec une ligne d'en-tête. |
| [`@std.dotenv`] | Fichiers `.env` de lignes `NAME=value`. |
| [`@std.serialize`] | Valeurs Lua comme code source Lua, et dans l'autre sens, dans un ordre déterministe. |
| [`@std.schema`] | Vérifie qu'une valeur a la forme qu'une description donne. |
| [`@std.markdown`] | Markdown comme arbre syntaxique ou comme HTML, avec un bloc de métadonnées. |
| [`@std.html`] | Analyse du HTML comme le ferait un navigateur, et échappement du texte pour une page HTML. |

Décoder un texte qui n'est pas valide renvoie `nil`, un message et un code. Encoder une valeur que le format ne peut pas contenir lève une erreur. Par exemple, [`json.encode`] refuse `math.huge`, car JSON n'a pas d'infini.

## Voir aussi

- [Lire des fichiers de configuration](../guides/settings.md) : lire des fichiers TOML, YAML, JSON et `.env`.
- [Analyser du texte](../guides/parsing.md) : lire du CSV et du Markdown.

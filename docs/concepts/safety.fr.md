---
title: Sûrs par défaut
order: 70
---

# Sûrs par défaut

La bibliothèque standard choisit le comportement sûr quand vous ne précisez rien. Chaque défaut protège contre un échec courant : des données perdues, de la mémoire épuisée par une entrée malveillante, ou un programme qui attend sans fin. Vous pouvez changer la plupart de ces défauts avec une option, et chaque module l'indique sur sa page. Un changement dans le code se voit, donc le lecteur voit la décision.

## Refuser une suppression sans condition

[`@std.sql`] refuse de supprimer ou de modifier une table entière par accident. Une suppression demande une condition, ou bien l'appel explicite `all_rows()` pour toute la table :

```lua
local sql = require("@std.sql")

local items = sql.table("items", { id = sql.id(), name = sql.text() })
local db = assert(sql.open("sqlite::memory:", { schema = { items } }))
assert(db:sync())
db:delete(items) --> error: sql: delete without a condition
```

## Écrire les fichiers d'un seul coup

`write` de [`@std.fs`] avec `atomic = true` écrit un fichier temporaire, puis le renomme par-dessus l'ancien. Un lecteur voit soit l'ancien fichier, soit le remplacement complet. Il ne voit jamais la moitié du remplacement, même si le programme s'arrête au milieu.

## Limiter ce que la décompression produit

[`@std.compress`] arrête la décompression à 64 MiB, sauf si vous passez `max`. Un petit fichier compressé peut se dilater jusqu'à des gigaoctets. La limite empêche un tel fichier de consommer toute la mémoire.

## Limiter ce qu'une requête peut envoyer

[`@std.http.server`] lit au plus 64 KiB d'en-têtes de requête, et un corps de requête d'au plus 4 MiB. Définissez `body_limit` dans `server.app` pour changer la limite du corps.

[`@std.net`] arrête une ligne de plus de 64 KiB, et renvoie le code `too_long` au lieu de continuer à lire.

## Arrêter une expression régulière qui revient trop en arrière

Avec `match_limit` défini, [`@std.regex`] arrête une correspondance qui demande trop de travail, et renvoie le code `limit`. Définissez-le quand le motif s'applique à un texte venu de l'extérieur.

## Attendre une base verrouillée, puis échouer

[`@std.sqlite`] active les clés étrangères et le journal en écriture anticipée (write-ahead logging), et il attend jusqu'à 5 secondes un verrou avant d'échouer. Son option `untrusted` limite ce que le SQL peut faire. Utilisez-la pour du SQL ou pour un fichier de base venu d'ailleurs.

## Vérifier les certificats par défaut

[`@std.tls`] vérifie chaque certificat et chaque nom par rapport aux racines de confiance du système. L'option `insecure = true` saute ces vérifications, et le programme écrit alors un avertissement sur stderr.

## Lancer des programmes sans shell

[`@std.process`] lance un programme à partir d'une liste d'arguments. Il ne passe jamais les arguments par un shell, donc un nom de fichier contenant un espace ou un point-virgule ne peut pas lancer une autre commande. Son option `timeout` arrête le programme et chaque programme qu'il a lancé.

## Garder les archives dans leur dossier

[`@std.archive`] refuse d'extraire une entrée dont le chemin sort du dossier de destination, par `..` ou par un lien.

## Pourquoi les défauts protègent

L'alternative est une API qui fonctionne jusqu'à ce que l'entrée soit inhabituelle, puis échoue d'une façon que vous n'aviez pas prévue. Les défauts de luna échouent tôt et expliquent pourquoi, avec un code que vous pouvez vérifier. Vous assouplissez un défaut en écrivant une option, et l'option reste dans le code pour le lecteur suivant.

Voir aussi : [Codes d'erreur](errors.md) pour les codes que ces limites renvoient, et [La bibliothèque standard](std.md) pour la convention qu'elles suivent.

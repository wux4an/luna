---
title: Appeler une API HTTP
order: 160
---

# Appeler une API HTTP

[`@std.http.client`] envoie des requêtes et lit les réponses. `client.fetch` envoie une requête avec un client par défaut. `client.new` crée un client qui garde ses réglages, comme l'URL de base et les en-têtes, pour de nombreuses requêtes. Les exemples ci-dessous appellent `api.example.com`, qui demande un accès réseau : ils ne tournent donc pas dans les tests.

## Obtenir une ressource

Appelez `client.fetch` avec une URL. Elle renvoie une réponse, ou `nil`, un message et un code. Un statut 404 ou 500 reste une réponse : vérifiez `ok` avant de lire le corps :

```lua no-run
local client = require("@std.http.client")

local res, message, code = client.fetch("https://api.example.com/users/1")
if not res then
  error(message .. " (" .. code .. ")")
end
if res.ok then
  print(res:json().name)
else
  print("status " .. res.status)
end
```

`res:json()` décode le corps avec [`@std.json`]. Utilisez `res:text()` pour lire le corps sous forme de texte.

## Envoyer du JSON

Passez la valeur dans `json`. Le client règle le type de contenu et encode la valeur en JSON. L'option `method` règle le verbe :

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/users", {
  method = "POST",
  json = { name = "Ana", tags = { "admin" } },
}))
print(res.status)
```

## Ajouter une chaîne de requête

Passez les paramètres dans `query`. Le client les échappe et les ajoute à l'URL :

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/search", {
  query = { q = "lua 5.1", page = 2 },
}))
print(res.url)
```

## Garder les réglages dans un client

`client.new` renvoie un client avec une URL de base, des en-têtes et un délai. Chaque appel prend un chemin relatif à l'URL de base. Fermez le client quand vous n'en avez plus besoin :

```lua no-run
local client = require("@std.http.client")

local api = client.new({
  base_url = "https://api.example.com",
  headers = { authorization = "Bearer not-a-real-key" },
  timeout = 10,
})

local res = assert(api:fetch("/users/1"))
print(res.status)
api:close()
```

L'option `timeout` est en secondes. Une requête qui dure plus longtemps échoue avec un message et le code `timeout`.

## Lire une grande réponse par morceaux

Une réponse peut se lire par morceaux, pour qu'un grand corps ne tienne pas entièrement en mémoire. `response:read` renvoie les `n` octets suivants, et `response:lines` renvoie un itérateur sur les lignes :

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/export.csv"))
for line in res:lines() do
  print(line)
end
```

## Ce qui peut mal tourner

- Un résultat `nil` avec un code, comme `timeout`, signifie que la requête n'a pas reçu de réponse. Lisez le message, puis vérifiez l'URL et le réseau.
- Un statut 401 ou 403 signifie que le serveur a refusé les identifiants. Vérifiez la clé, et ne l'écrivez pas dans le code : lisez-la avec [`@std.env`].
- Une réponse dont `ok` vaut `false` n'est pas une erreur du client. Vérifiez le statut et le corps.

## Voir aussi

- [Servir du HTTP](server.md) : répondre aux requêtes qu'un client envoie.
- [Lire les fichiers de configuration](settings.md) : lire l'URL de base et les clés depuis la configuration.

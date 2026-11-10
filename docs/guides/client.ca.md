---
title: Crida una API HTTP
order: 160
---

# Crida una API HTTP

[`@std.http.client`] envia peticions i llegeix les respostes. `client.fetch` envia una petició amb un client per defecte. `client.new` crea un client que conserva la seva configuració, com la URL base i les capçaleres, per a moltes peticions. Els exemples següents criden `api.example.com`, que necessita xarxa, i per això no s'executen en les proves.

## Obtén un recurs

Crida `client.fetch` amb una URL. Retorna una resposta, o `nil`, un missatge i un codi. Un estat 404 o 500 també és una resposta, així que revisa `ok` abans de llegir el cos:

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

`res:json()` descodifica el cos amb [`@std.json`]. Fes servir `res:text()` per tenir el cos com a text.

## Envia JSON

Passa el valor en `json`. El client estableix el tipus de contingut, i codifica el valor com a JSON. L'opció `method` estableix el verb:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/users", {
  method = "POST",
  json = { name = "Ana", tags = { "admin" } },
}))
print(res.status)
```

## Afegeix una cadena de consulta

Passa els paràmetres en `query`. El client els escapa i els afegeix a la URL:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/search", {
  query = { q = "lua 5.1", page = 2 },
}))
print(res.url)
```

## Guarda la configuració en un client

`client.new` retorna un client amb una URL base, capçaleres i un límit de temps. Cada crida pren un camí relatiu a la URL base. Tanca el client quan ja no el necessitis:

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

L'opció `timeout` és en segons. Una petició que triga més falla amb un missatge i el codi `timeout`.

## Llegeix una resposta gran per parts

Una resposta es pot llegir per parts, així un cos gran no ha de cabre a la memòria de cop. `response:read` retorna els següents `n` bytes, i `response:lines` retorna un iterador sobre les línies:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/export.csv"))
for line in res:lines() do
  print(line)
end
```

## Què pot sortir malament

- Un resultat `nil` amb un codi, com `timeout`, vol dir que la petició no ha obtingut resposta. Llegeix el missatge, i revisa la URL i la xarxa.
- Un estat 401 o 403 vol dir que el servidor ha refusat les credencials. Revisa la clau, i no l'escriguis al codi: llegeix-la de [`@std.env`].
- Una resposta amb `ok` a `false` no és un error del client. Revisa l'estat i el cos.

## Vegeu també

- [Serveix HTTP](server.md): respondre les peticions que envia un client.
- [Llegeix fitxers de configuració](settings.md): llegir la URL base i les claus de la configuració.

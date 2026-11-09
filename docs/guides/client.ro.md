---
title: Apelează un API HTTP
order: 160
---

# Apelează un API HTTP

[`@std.http.client`] trimite cereri și citește răspunsurile. `client.fetch` trimite o cerere cu un client implicit. `client.new` creează un client care își păstrează setările, cum ar fi adresa de bază și anteturile, pentru multe cereri. Exemplele de mai jos apelează `api.example.com`, care are nevoie de rețea, deci blocurile lor nu rulează în teste.

## Obține o resursă

Apelează `client.fetch` cu o adresă URL. Returnează un răspuns, sau `nil`, un mesaj și un cod. Un status 404 sau 500 este tot un răspuns, deci verifică `ok` înainte să citești conținutul:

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

`res:json()` decodează conținutul cu [`@std.json`]. Folosește `res:text()` pentru conținutul ca text.

## Trimite JSON

Pune valoarea în `json`. Clientul setează tipul de conținut și codifică valoarea ca JSON. Opțiunea `method` setează verbul:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/users", {
  method = "POST",
  json = { name = "Ana", tags = { "admin" } },
}))
print(res.status)
```

## Adaugă un șir de interogare

Pune parametrii în `query`. Clientul îi scapă și îi adaugă la adresa URL:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/search", {
  query = { q = "lua 5.1", page = 2 },
}))
print(res.url)
```

## Păstrează setările într-un client

`client.new` returnează un client cu o adresă de bază, anteturi și un timeout. Fiecare apel primește o cale relativă la adresa de bază. Închide clientul când nu mai ai nevoie de el:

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

Opțiunea `timeout` este în secunde. O cerere care durează mai mult eșuează cu un mesaj și codul `timeout`.

## Citește un răspuns mare pe bucăți

Un răspuns poate fi citit pe bucăți, ca un conținut mare să nu trebuiască să încapă în memorie deodată. `response:read` returnează următorii `n` octeți, iar `response:lines` returnează un iterator peste linii:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/export.csv"))
for line in res:lines() do
  print(line)
end
```

## Ce poate merge prost

- Un rezultat `nil` cu un cod, cum ar fi `timeout`, înseamnă că cererea nu a primit un răspuns. Citește mesajul și verifică adresa URL și rețeaua.
- Un status 401 sau 403 înseamnă că serverul a refuzat datele de autentificare. Verifică cheia și nu o scrie în cod: citește-o cu [`@std.env`].
- Un răspuns cu `ok` pe `false` nu este o eroare a clientului. Verifică statusul și conținutul.

## Vezi și

- [Servește HTTP](server.md): răspunsul la cererile pe care le trimite un client.
- [Citește fișierele de configurare](settings.md): citirea adresei de bază și a cheilor din configurare.

---
title: Llamar a una API HTTP
order: 160
---

# Llamar a una API HTTP

[`@std.http.client`] envía peticiones y lee las respuestas. `client.fetch` envía una petición con un cliente por defecto. `client.new` crea un cliente que guarda sus ajustes, como la URL base y las cabeceras, para muchas peticiones. Los ejemplos de abajo llaman a `api.example.com`, que necesita red, así que no se ejecutan en las pruebas.

## Obtener un recurso

Llama a `client.fetch` con una URL. Devuelve una respuesta, o `nil`, un mensaje y un código. Un estado 404 o 500 sigue siendo una respuesta, así que revisa `ok` antes de leer el cuerpo:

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

`res:json()` decodifica el cuerpo con [`@std.json`]. Usa `res:text()` para leer el cuerpo como texto.

## Enviar JSON

Pasa el valor en `json`. El cliente pone el tipo de contenido y codifica el valor como JSON. La opción `method` define el verbo:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/users", {
  method = "POST",
  json = { name = "Ana", tags = { "admin" } },
}))
print(res.status)
```

## Añadir una cadena de consulta

Pasa los parámetros en `query`. El cliente los escapa y los añade a la URL:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/search", {
  query = { q = "lua 5.1", page = 2 },
}))
print(res.url)
```

## Guardar los ajustes en un cliente

`client.new` devuelve un cliente con una URL base, cabeceras y un límite de tiempo. Cada llamada toma una ruta relativa a la URL base. Cierra el cliente cuando ya no lo necesites:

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

La opción `timeout` va en segundos. Una petición que tarda más falla con un mensaje y el código `timeout`.

## Leer una respuesta grande por partes

Una respuesta se puede leer por partes, así un cuerpo grande no tiene que caber en memoria de una vez. `response:read` devuelve los siguientes `n` bytes, y `response:lines` devuelve un iterador sobre las líneas:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/export.csv"))
for line in res:lines() do
  print(line)
end
```

## Qué puede salir mal

- Un resultado `nil` con un código, como `timeout`, significa que la petición no obtuvo respuesta. Lee el mensaje, y revisa la URL y la red.
- Un estado 401 o 403 significa que el servidor rechazó las credenciales. Revisa la clave, y no la escribas en el código: léela con [`@std.env`].
- Una respuesta con `ok` en `false` no es un error del cliente. Revisa el estado y el cuerpo.

## Ver también

- [Servir HTTP](server.md): responder a las peticiones que envía un cliente.
- [Leer archivos de configuración](settings.md): leer la URL base y las claves desde la configuración.

---
title: Call an HTTP API
order: 160
---

# Call an HTTP API

[`@std.http.client`] sends requests and reads the answers. `client.fetch` sends one request with a default client. `client.new` makes a client that keeps its settings, such as the base URL and the headers, for many requests. The examples below call `api.example.com`, which needs a network, so they do not run in the tests.

## Get a resource

Call `client.fetch` with a URL. It returns a response, or `nil`, a message and a code. A status of 404 or 500 is still a response, so check `ok` before you read the body:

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

`res:json()` decodes the body with [`@std.json`]. Use `res:text()` for the body as text.

## Send JSON

Pass the value in `json`. The client sets the content type, and it encodes the value as JSON. The `method` option sets the verb:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/users", {
  method = "POST",
  json = { name = "Ana", tags = { "admin" } },
}))
print(res.status)
```

## Add a query string

Pass the parameters in `query`. The client escapes them and adds them to the URL:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/search", {
  query = { q = "lua 5.1", page = 2 },
}))
print(res.url)
```

## Keep the settings in a client

`client.new` returns a client with a base URL, headers and a timeout. Each call takes a path relative to the base URL. Close the client when you no longer need it:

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

The `timeout` option is in seconds. A request that takes longer fails with a message and the code `timeout`.

## Read a large response in parts

A response can be read in parts, so a large body does not have to fit in memory at once. `response:read` returns the next `n` bytes, and `response:lines` returns an iterator over the lines:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/export.csv"))
for line in res:lines() do
  print(line)
end
```

## What can go wrong

- A `nil` result with a code, such as `timeout`, means the request did not get an answer. Read the message, and check the URL and the network.
- A status of 401 or 403 means the server refused the credentials. Check the key, and do not write it into the code: read it from [`@std.env`].
- A response with `ok` set to `false` is not an error from the client. Check the status and the body.

## See also

- [Serve HTTP](server.md): answering the requests that a client sends.
- [Read configuration files](settings.md): reading the base URL and the keys from configuration.

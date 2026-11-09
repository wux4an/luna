---
title: Chame uma API HTTP
order: 160
---

# Chame uma API HTTP

[`@std.http.client`] envia requisições e lê as respostas. `client.fetch` envia uma requisição com um cliente padrão. `client.new` cria um cliente que mantém as suas configurações, como a URL base e os cabeçalhos, para muitas requisições. Os exemplos abaixo chamam `api.example.com`, que precisa de rede, então não rodam nos testes.

## Obtenha um recurso

Chame `client.fetch` com uma URL. Ela retorna uma resposta, ou `nil`, uma mensagem e um código. Um status 404 ou 500 ainda é uma resposta, então verifique `ok` antes de ler o corpo:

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

`res:json()` decodifica o corpo com [`@std.json`]. Use `res:text()` para o corpo como texto.

## Envie JSON

Passe o valor em `json`. O cliente define o tipo do conteúdo e codifica o valor como JSON. A opção `method` define o verbo:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/users", {
  method = "POST",
  json = { name = "Ana", tags = { "admin" } },
}))
print(res.status)
```

## Adicione uma string de consulta

Passe os parâmetros em `query`. O cliente os escapa e os adiciona à URL:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/search", {
  query = { q = "lua 5.1", page = 2 },
}))
print(res.url)
```

## Mantenha as configurações em um cliente

`client.new` retorna um cliente com uma URL base, cabeçalhos e um tempo limite. Cada chamada recebe um caminho relativo à URL base. Feche o cliente quando não precisar mais dele:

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

A opção `timeout` está em segundos. Uma requisição que demora mais falha com uma mensagem e o código `timeout`.

## Leia uma resposta grande em partes

Uma resposta pode ser lida em partes, para que um corpo grande não precise caber na memória de uma vez. `response:read` retorna os próximos `n` bytes, e `response:lines` retorna um iterador sobre as linhas:

```lua no-run
local client = require("@std.http.client")

local res = assert(client.fetch("https://api.example.com/export.csv"))
for line in res:lines() do
  print(line)
end
```

## O que pode dar errado

- Um resultado `nil` com um código, como `timeout`, significa que a requisição não obteve resposta. Leia a mensagem e verifique a URL e a rede.
- Um status 401 ou 403 significa que o servidor recusou as credenciais. Verifique a chave, e não a escreva no código: leia-a de [`@std.env`].
- Uma resposta com `ok` igual a `false` não é um erro do cliente. Verifique o status e o corpo.

## Veja também

- [Sirva HTTP](server.md): responder às requisições que um cliente envia.
- [Leia arquivos de configuração](settings.md): ler a URL base e as chaves de uma configuração.

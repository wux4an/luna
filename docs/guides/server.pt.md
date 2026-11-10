---
title: Servir HTTP
order: 150
---

# Servir HTTP

[`@std.http.server`] constrói uma aplicação web: rotas que casam um método e um caminho, os manipuladores que as respondem, e middleware que roda antes ou depois de cada requisição. Este guia constrói uma pequena aplicação, testa-a sem rede e depois a serve.

## Adicionar uma rota

Crie a aplicação com `server.app()`. Cada rota é um método, como `app:get`, um caminho e um manipulador. Um segmento do caminho que começa com `:` é um parâmetro, e o manipulador o lê com `c:param`:

```lua
local server = require("@std.http.server")
local app = server.app()

app:get("/hello/:name", function(c)
  return c:text("Hello, " .. c:param("name") .. "!")
end)

local res = app:test({ method = "GET", path = "/hello/Ada" })
res.status --> 200
res:text() --> "Hello, Ada!"
```

O manipulador retorna a resposta. `c:text` responde com texto, `c:html` com HTML e `c:json` com JSON.

## Ler JSON de uma requisição

`c:json_body` decodifica o corpo de uma requisição como JSON. Defina o status da resposta com `c:status` antes de responder:

```lua
local server = require("@std.http.server")
local app = server.app()

app:post("/users", function(c)
  local user = c:json_body()
  return c:status(201):json({ id = 1, name = user.name })
end)

local res = app:test({ method = "POST", path = "/users", json = { name = "Ana" } })
res.status --> 201
res:json().name --> "Ana"
```

## Ler um corpo grande conforme ele chega

`c:body` lê o corpo inteiro antes de retornar, o que é adequado para um formulário ou um documento JSON. Um envio que você quer verificar, contar ou gravar em disco em pedaços precisa de `stream_request_body = true` nas opções da aplicação. Então `c:body_reader` oferece `read(n)`, que retorna até `n` bytes conforme chegam, e `nil` no fim:

```lua
local http = require("@std.http")
local server = require("@std.http.server")
local app = server.app({ stream_request_body = true })

app:post("/upload", function(c)
  local body = c:body_reader()
  -- The first bytes decide. A refused upload is not read any further.
  if body:read(4) ~= "PK\3\4" then return http.error.unsupported_media_type("a zip file expected") end
  local size = 4
  local piece = body:read()
  while piece do
    size = size + #piece
    piece = body:read()
  end
  return c:text("received " .. size .. " bytes")
end)

app:test({ method = "POST", path = "/upload", body = "PK\3\4 and more" }):text() --> "received 13 bytes"
app:test({ method = "POST", path = "/upload", body = "plain text" }).status --> 415
```

Os limites continuam valendo enquanto o corpo é recebido em fluxo. O servidor responde `413` quando o corpo passa do `body_limit` da aplicação (4 MiB por padrão; aumente `limits.body_bytes` em `listen` para envios maiores), e `408` quando o cliente para de enviar. Um corpo é lido uma vez: depois de `c:body_reader`, `c:body`, `c:form` e `c:bind` geram um erro.

## Escolher os métodos e o cabeçalho Server

Uma aplicação aceita os métodos padrão (exceto `TRACE`) e responde `501` a qualquer outro. Passe `methods` para aceitar menos: a lista é o conjunto completo, então você deve incluir `HEAD` e `OPTIONS` se os quiser. O cabeçalho `Server` vem desativado por padrão; `server_header = true` envia o `name` da aplicação:

```lua
local server = require("@std.http.server")
local app = server.app({ name = "notes", server_header = true, methods = { "GET", "HEAD", "OPTIONS" } })
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).headers.server --> "notes"
app:test({ method = "DELETE", path = "/" }).status --> 501
```

## Ler valores da string de consulta

`c:query` lê um valor da string de consulta, e `c:query_int` o lê como número inteiro. Um padrão vale quando o valor falta:

```lua
local server = require("@std.http.server")
local app = server.app()

app:get("/items", function(c)
  local page = c:query_int("page", 1)
  return c:text("page " .. page)
end)

app:test({ method = "GET", path = "/items?page=3" }):text() --> "page 3"
app:test({ method = "GET", path = "/items" }):text() --> "page 1"
```

## Servir arquivos de um diretório

`mw.static` responde às requisições de arquivos de um diretório. É um middleware, então o adicione com `app:use`. Seu primeiro argumento é o diretório:

```lua
local server = require("@std.http.server")
local mw = require("@std.http.middleware")
local fs = require("@std.fs")
assert(fs.write("public/index.html", "<h1>Hi</h1>", { parents = true }))

local app = server.app()
app:use(mw.static("public"))

local res = app:test({ method = "GET", path = "/index.html" })
res.status --> 200
res:text() --> "<h1>Hi</h1>"
```

## Adicionar middleware

O middleware roda antes de cada rota e pode alterar a requisição ou a resposta. `mw.logger` escreve uma linha para cada requisição, e `mw.request_id` adiciona um identificador a cada resposta. Este exemplo guarda as linhas de log em uma tabela em vez de escrevê-las:

```lua
local server = require("@std.http.server")
local mw = require("@std.http.middleware")

local lines = {}
local app = server.app()
app:use(mw.logger({ output = function(line) lines[#lines + 1] = line end }))
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).status --> 200
#lines --> 1
```

## Responder a erros

Um manipulador que gera um erro recebe a resposta `500`, e o servidor continua rodando. O servidor escreve o método, o caminho e o erro na stderr. Uma rota que não existe recebe `404`:

```lua
local server = require("@std.http.server")
local app = server.app()
app:get("/boom", function() error("broken") end)

app:test({ method = "GET", path = "/boom" }).status --> 500
app:test({ method = "GET", path = "/nope" }).status --> 404
```

## Escutar em uma porta

`app:listen` inicia o servidor e espera por requisições. Ele não retorna até o programa parar. Use uma porta livre na máquina, e um host que você consiga acessar, como `127.0.0.1`:

```lua no-run
local server = require("@std.http.server")
local app = server.app()

app:get("/", function(c) return c:text("ok") end)
assert(app:listen("127.0.0.1:8080"))
```

Abra `http://127.0.0.1:8080/` em um navegador, ou rode `curl` contra ele. Pare o programa com `Ctrl-C`.

## O que pode dar errado

- Uma porta que outro programa usa faz `listen` falhar. Escolha outra porta, ou pare o programa que a usa.
- Uma aplicação não tem um segredo próprio. Um middleware que precisa de uma chave, como `mw.flash` ou `mw.encrypt_cookie`, a recebe como opção própria.
- Um corpo de requisição que não é JSON faz `c:json_body` gerar um erro. O servidor responde `400` com uma mensagem que diz que o corpo não é JSON. Verifique o corpo com [`@std.schema`] antes de usá-lo.

## Veja também

- [Chamar uma API HTTP](client.md): o outro lado das mesmas requisições.
- [Usar um banco de dados](database.md): guardar o que os manipuladores respondem.

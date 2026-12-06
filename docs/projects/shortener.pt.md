---
title: Um encurtador de links
order: 20
---

# Um encurtador de links

Ao final, você terá um servidor web. Ele transforma um endereço longo em um código curto, redireciona `/código` para o endereço longo e conta as visitas. Os seus testes rodam sem rede. Você também gera o programa para um servidor arm64.

O servidor usa [`@std.http`] para as suas rotas e respostas, [`@std.sql`] para o banco de dados e [`@std.random`] para os códigos. Você não escreve SQL.

## Criar o projeto

```sh
luna init shortener
cd shortener
rm src/greet.lua tests/greet_test.lua
```

## Declarar a tabela

A tabela de links é uma declaração. O [`@std.sql`] a cria no banco de dados e verifica cada valor que você insere.

```lua no-run
-- src/links.lua
local sql = require("@std.sql")

-- Uma linha por link curto. `code` é a parte depois do host: /abc123.
return sql.table("links", {
  id = sql.id(),
  code = sql.text{unique = true},
  url = sql.text(),
  hits = sql.integer{default = 0},
  created_at = sql.time{default = sql.now},
})
```

`sql.text{unique = true}` faz o banco de dados recusar uma segunda linha com o mesmo código. O `sql.now` preenche a hora de cada linha que você insere.

## Escrever as rotas

A aplicação é uma função do banco de dados. `app:post` e `app:get` recebem um caminho e uma função que retorna a resposta. A função recebe a requisição como `c`. `c:json_body()` lê o corpo como JSON, e `c:param("code")` lê a parte `:code` do caminho. `c:status(201):json(...)` responde com um código de status e um corpo JSON.

```lua no-run
-- src/app.lua
local http = require("@std.http")
local server = require("@std.http.server")
local random = require("@std.random")
local links = require("links")

-- Os caracteres de um código: sem 0, 1 nem l, que se parecem com outros caracteres.
local ALPHABET = {}
for c in ("abcdefghijkmnopqrstuvwxyz23456789"):gmatch(".") do
  ALPHABET[#ALPHABET + 1] = c
end

-- Um código de seis caracteres, do gerador aleatório do sistema.
local function new_code()
  local chars = {}
  for i = 1, 6 do
    chars[i] = random.secure:choice(ALPHABET)
  end
  return table.concat(chars)
end

local M = {}

-- A aplicação sobre o banco de dados `db` (uma conexão aberta de @std.sql).
function M.new(db)
  local app = server.app()

  app:post("/links", function(c)
    local body = c:json_body()
    if type(body) ~= "table" or type(body.url) ~= "string" or not body.url:match("^https?://") then
      return c:status(422):json({error = "url must start with http:// or https://"})
    end
    local row = assert(db:insert(links, {code = new_code(), url = body.url}))
    return c:status(201):json({code = row.code, url = row.url})
  end)

  app:get("/:code", function(c)
    local row = db:first(links:where{code = c:param("code")})
    if not row then
      return c:status(404):json({error = "no such link"})
    end
    assert(db:update(links:where{id = row.id}, {["hits +"] = 1}))
    return c:redirect(row.url, http.status.found)
  end)

  app:get("/links/:code", function(c)
    local row = db:first(links:where{code = c:param("code")})
    if not row then
      return c:status(404):json({error = "no such link"})
    end
    return c:json({code = row.code, url = row.url, hits = row.hits})
  end)

  return app
end

return M
```

`db:update(..., {["hits +"] = 1})` soma um à coluna no banco de dados, então duas visitas ao mesmo tempo nunca perdem uma contagem. Uma requisição para um código desconhecido responde 404.

## Iniciar o servidor

O ponto de entrada abre o banco de dados, cria a tabela e escuta na porta 8080:

```lua no-run
-- src/main.lua
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

local db = assert(sql.open("sqlite:shortener.db", {schema = {links}}))
assert(db:sync())
assert(app.new(db):listen(":8080"))
```

`db:sync()` cria a tabela se ela não existir, e a altera quando a declaração muda. O arquivo `shortener.db` aparece no diretório onde o servidor inicia.

## Testar sem rede

O `app:test` envia uma requisição pelas mesmas rotas e retorna a resposta. Os testes usam um banco de dados em memória, então cada teste começa vazio:

```lua no-run
-- tests/app_test.lua
local test = require("@std.test")
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

test.describe("shortener", function()
  local db

  test.before_each(function()
    db = assert(sql.open("sqlite::memory:", {schema = {links}}))
    assert(db:sync())
  end)

  test("creates a short link", function()
    local res = app.new(db):test({method = "POST", path = "/links", json = {url = "https://example.com/a"}})
    test.eq(res.status, 201)
    test.eq(#res:json().code, 6)
  end)

  test("redirects and counts the hit", function()
    local server = app.new(db)
    local code = server:test({method = "POST", path = "/links", json = {url = "https://example.com/a"}}):json().code
    local res = server:test({method = "GET", path = "/" .. code})
    test.eq(res.status, 302)
    test.eq(res.headers.location, "https://example.com/a")
    test.eq(server:test({method = "GET", path = "/links/" .. code}):json().hits, 1)
  end)

  test("refuses a url that is not http", function()
    local res = app.new(db):test({method = "POST", path = "/links", json = {url = "ftp://example.com"}})
    test.eq(res.status, 422)
  end)

  test("unknown codes are 404", function()
    test.eq(app.new(db):test({method = "GET", path = "/nope42"}).status, 404)
  end)
end)
```

```sh
luna test
```

```text
tests/app_test.lua (0.08 s)
  ✓ shortener > creates a short link
  ✓ shortener > redirects and counts the hit
  ✓ shortener > refuses a url that is not http
  ✓ shortener > unknown codes are 404

4 test(s) in 1 file(s): 4 passed, 0 failed (0.1 s)
```

## Executar o servidor

Gere o programa para esta máquina e depois inicie-o:

```sh
luna build
./dist/shortener
```

```text
☾ luna build  shortener 0.1.0 · speed · linux/amd64
  ✓ resolve
  ✓ compile     3 objects
  ✓ link        4.4 MB
● built shortener 0.1.0 in 67.2 s
  dist/shortener   4.4 MB
```

O relatório também lista os módulos que o binário inclui, como faz o relatório do [comando de tarefas](todo.md). O servidor não imprime nada. Em outro terminal, crie um link:

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"url":"https://example.com/docs"}' localhost:8080/links
```

```text
{"url":"https://example.com/docs","code":"6hz925"}
```

Siga o código. O servidor responde com um redirecionamento para o endereço longo:

```sh
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' localhost:8080/6hz925
```

```text
302 https://example.com/docs
```

Leia as estatísticas do link. O redirecionamento contou uma visita:

```sh
curl -s localhost:8080/links/6hz925
```

```text
{"url":"https://example.com/docs","hits":1,"code":"6hz925"}
```

O servidor não tem login. Qualquer pessoa que alcance a porta 8080 pode criar links, então coloque-o atrás de um proxy ou de um firewall antes de publicá-lo.

## Gerar para um servidor arm64

Gere o mesmo programa para `linux/arm64`, e dê ao binário um nome próprio:

```sh
luna build -t linux/arm64 -o dist/shortener-arm64
```

```text
☾ luna build  shortener 0.1.0 · speed · linux/arm64
  ✓ resolve
  ✓ compile     3 objects
  ✓ link        4.3 MB
● built shortener 0.1.0 in 357.7 s
  dist/shortener-arm64   4.3 MB
```

A primeira compilação para um alvo é lenta. Este programa levou cerca de seis minutos aqui, porque o luna compila cada módulo padrão que ele usa para esse alvo. O luna guarda os módulos compilados no cache, então as compilações seguintes são mais rápidas. Este programa ainda leva dezenas de segundos, porque usa muitos módulos. Copie `dist/shortener-arm64` para um servidor Linux arm64 para executá-lo.

Próximo passo: [Um resumo de logs](digest.md).

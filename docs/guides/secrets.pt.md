---
title: Fazer hash de senhas e criptografar dados
order: 220
---

# Fazer hash de senhas e criptografar dados

O luna tem a criptografia da sua biblioteca padrão em três módulos: [`@std.password`] guarda senhas, [`@std.crypto`] faz hash, assina e criptografa dados, e [`@std.random`] gera valores que um atacante não consegue adivinhar. Use as funções deste guia, e nunca escreva sua própria cifra nem seu próprio hash de senha.

## Guardar uma senha

[`password.hash`] gera um hash Argon2id de uma senha. Ele adiciona um salt aleatório, então a mesma senha gera um hash diferente a cada vez. Guarde o hash, nunca a senha. [`password.verify`] confere uma senha com o hash guardado:

```lua
local password = require("@std.password")

local stored = assert(password.hash("correct horse battery"))
stored:sub(1, 10) --> "$argon2id$"

password.verify("correct horse battery", stored) --> true
password.verify("wrong guess", stored) --> false
```

Um hash gerado por uma versão antiga, ou com configurações mais fracas, deve ser substituído após a próxima verificação bem-sucedida. [`password.needs_rehash`] informa quando isso acontece.

## Calcular o hash de dados

[`crypto.hash`] retorna o digest de alguns dados como texto hexadecimal em minúsculas. [`crypto.sha256`] faz o mesmo, com o algoritmo escrito no nome:

```lua
local crypto = require("@std.crypto")

crypto.hash("sha256", "hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
crypto.sha256("hello") --> "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
```

O digest de um arquivo grande é calculado em partes com [`crypto.hasher`]. Chame `update` para cada parte, e `digest` uma única vez. O digest das partes é igual ao digest do todo.

## Assinar dados com uma chave

[`crypto.hmac`] gera um código de mensagem a partir de uma chave secreta. Quem tem a chave pode conferi-lo, e ninguém mais consegue gerá-lo. Compare dois códigos com [`crypto.equal`], que leva o mesmo tempo quer os códigos difiram no início, quer no fim:

```lua
local crypto = require("@std.crypto")

local key = "not-a-real-key"
local tag = crypto.hmac("sha256", key, "order 42")

crypto.equal(tag, crypto.hmac("sha256", key, "order 42")) --> true
crypto.equal(tag, crypto.hmac("sha256", key, "order 43")) --> false
```

## Criptografar e descriptografar dados

[`crypto.chacha20_poly1305`] criptografa dados com uma chave de 32 bytes. Sua função `seal` escolhe um nonce aleatório e retorna os dados criptografados com ele. `open` descriptografa os dados, e falha quando eles foram alterados:

```lua
local crypto = require("@std.crypto")

local key = crypto.random(32)
local sealed = crypto.chacha20_poly1305.seal(key, "the plans")

crypto.chacha20_poly1305.open(key, sealed) --> "the plans"
```

Crie a chave uma vez, e guarde-a em um lugar seguro. Nunca reutilize um nonce com a mesma chave: `seal` gera um nonce novo a cada vez, então você não precisa gerenciá-los.

## Gerar tokens aleatórios

[`random.secure`] é um gerador apoiado na fonte de aleatoriedade do sistema. [`crypto.random`] retorna bytes aleatórios brutos, e [`uuid.v4`] retorna um identificador aleatório:

```lua
local crypto = require("@std.crypto")
local uuid = require("@std.uuid")

#crypto.random(16) --> 16
#uuid.v4() --> 36
```

Use esses valores para tokens, chaves e identificadores de sessão. Use [`@std.random`] para os valores de uma simulação ou de um teste, em que a mesma semente deve gerar os mesmos números: [`random.new`] recebe uma semente.

## Manter as chaves fora do código

Leia uma chave do ambiente, ou de um arquivo que não está no repositório, com [`env.get`]. Não coloque uma chave no código-fonte, em um teste ou em um binário:

```lua no-run
local env = require("@std.env")
local key = assert(env.get("APP_SECRET"), "APP_SECRET is not set")
```

## O que pode dar errado

- [`password.verify`] retorna `nil`, uma mensagem e um código quando o texto guardado não é um hash que o luna conheça. Trate isso como falha, e não aceite a senha.
- `crypto.chacha20_poly1305.open` retorna `nil` quando os dados foram alterados ou a chave está errada. Não use os dados que ele não conseguiu descriptografar.
- Uma chave de tamanho errado gera um erro. Confira o tamanho da chave onde a criar.

## Veja também

- [Ler arquivos de configuração](settings.md): ler as chaves a partir da configuração.
- [Servir HTTP](server.md): os cookies e as sessões de uma aplicação web.

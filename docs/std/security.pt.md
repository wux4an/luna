---
title: Segurança
order: 100
---

# Segurança

Estes módulos mantêm as senhas e os dados seguros. Use-os em vez de código próprio para cada uma destas tarefas.

| Módulo | Para que serve |
|---|---|
| [`@std.password`] | Hash de senhas com Argon2id, e verificações de hashes bcrypt. |
| [`@std.crypto`] | Resumos, HMAC, chaves, assinaturas, criptografia e derivação de chaves. |
| [`@std.hash`] | Hashes rápidos como CRC-32 e xxHash. Não servem para senhas nem segredos. |
| [`@std.tls`] | Conexões e servidores TLS, com certificados. |

Use [`@std.hash`] apenas para somas de verificação e tabelas. Uma soma de verificação mostra que os dados mudaram por acidente. Ela não impede um atacante, e [`@std.crypto`] tem os resumos que impedem.

## Veja também

- [Faça hash de senhas e criptografe dados](../guides/secrets.md): os módulos de segurança na prática.

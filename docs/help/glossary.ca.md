---
title: Glossari
order: 40
---

# Glossari

Les paraules que usa luna, amb el seu significat a la documentació de luna.

| Terme | Significat |
|---|---|
| binari | Un executable que fa `luna build`. Executa un sol programa, amb el runtime de Lua a dins. |
| bytecode | La forma compilada d'un fitxer Lua, que luna executa i guarda en cada binari. |
| memòria cau | El directori on `luna build` guarda el runtime compilat i els mòduls de @std. Vegeu [Variables d'entorn](../reference/environment.md). |
| fragment | Un tros de codi Lua que es carrega i s'executa com una unitat. |
| codi | L'identificador que luna imprimeix amb cada missatge, com `E0299` o `L1002`. Vegeu [Codis d'error i de lint](../reference/codes.md). |
| prova de documentació | Un exemple en un comentari de documentació o en una guia, que luna executa com a prova. |
| entrada | El script que inicia `luna run`, o que `luna build` converteix en un binari. |
| convenció d'errors | La manera com una funció de `@std` informa d'una fallada: retorna `nil`, un missatge i un codi. |
| guia | Una pàgina del lloc de documentació, escrita en Markdown al directori `docs/`. |
| element | Una funció, un valor, un tipus o un mètode documentat per `luna doc`. |
| nivell | Com d'estricte és un lint: `allow` és silenciós, `warn` és un avís i `deny` és un error. |
| lint | Una comprovació que `luna lint` fa sobre el codi Lua. |
| LuaLS | El servidor de llenguatge de Lua que luna executa per al lint, el format, la documentació i el suport als editors. Ve amb luna. |
| mòdul | Un fitxer Lua que carrega `require`, o un mòdul estàndard de `@std`. |
| mòdul mixt | Un mòdul de @std amb una API de Lua sobre un nucli natiu. El nucli fa la feina que Lua no pot fer bé. |
| projecte | Un directori amb un fitxer `Luna.toml`. |
| arrel | El directori d'un projecte: el directori més proper amb `Luna.toml`. Els noms de mòdul són relatius a ell. |
| script | Un fitxer Lua que executa `luna run`. |
| binari estàtic | Un executable que no necessita cap biblioteca compartida a la màquina on s'executa. Luna els compila amb la biblioteca de C musl. |
| objectiu | El sistema operatiu i la CPU per als quals es compila un binari, com `linux/arm64`. Vegeu [Objectius i modes d'optimització](../reference/targets.md). |
| tasca | Una unitat de feina que [`@std.async`] executa mentre les altres tasques esperen. |
| triple | Un objectiu escrit com `cpu-vendor-os-environment`, com `aarch64-unknown-linux-musl`. |

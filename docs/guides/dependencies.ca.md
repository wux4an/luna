---
title: Fer servir biblioteques d'altres
order: 85
---

# Fer servir biblioteques d'altres

Un projecte pot fer servir una biblioteca Lua d'un repositori git. `luna add` la nomena una vegada, `Luna.lock` la fixa a bytes exactes, i `luna run`, `luna test`, `luna build`, `luna lint` i `luna lsp` en troben els mòduls com si fossin teus. Luna no necessita el programa git: descarrega per HTTPS i compila C amb el seu propi compilador. Aquesta guia mostra com afegir, actualitzar i treure una dependència.

## Afegir una dependència

Anomena un repositori git com a Go, sense esquema:

```sh
luna add github.com/rxi/json.lua
luna add github.com/kikito/inspect.lua
```

```text
+ github.com/rxi/json.lua v0.1.2 (json)
+ github.com/kikito/inspect.lua v3.1.3 (inspect)
```

Luna escriu el requisit a la taula `[dependencies]` de `Luna.toml`, fixa els fitxers exactes a `Luna.lock` (puja'ls tots dos) i guarda una còpia dels mòduls a `.luna/deps/`, que llegeix l'editor. Després `require("json")` funciona.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Un requisit git `v0.1.2` accepta etiquetes noves compatibles (`>= 0.1.2, < 0.2.0`). `{ commit = "4f1c0de2" }` fixa un commit.

## Canviar una versió

`luna add nom@versió` fixa un requisit, `@commit` fixa un commit i `@latest` actualitza. Res més es mou si no ho demanes: una versió de `Luna.lock` que encara compleix tots els requisits es conserva.

```sh
luna add github.com/kikito/inspect.lua@v3.0.0
luna add github.com/rxi/json.lua@latest
```

## Mantenir els fitxers fidels al codi

`luna tidy` llegeix els mòduls que el teu codi requereix. Afegeix les dependències de `Luna.toml` que falten a `Luna.lock`, treu les que res no requereix, descarrega els fitxers que falten i comprova cada arbre fixat amb el seu hash. `luna tidy --check` no canvia res i surt amb 1 si alguna cosa canviaria, útil en CI.

```sh
luna tidy
luna tidy --check
```

Un mòdul que cap dependència dona és l'error `E1202`, i luna mai no endevina d'on ve: indica la font amb `luna add`.

## C en una dependència

Una dependència pot portar codi C amb el seu `build.lua`. Luna executa aquest script al sandbox de compilació quan el teu projecte compila, s'executa o es prova, compila el C amb el seu propi compilador per a cada target i només enllaça el mòdul als programes que el requereixen. El que l'script demana (descarregar amb `build.fetch`, executar un programa) necessita el teu permís, demanat en nom de la dependència; `--allow-run=<programa>` o `-A` a `luna build`, `luna run` i `luna test` el concedeix. Consulta [Executa codi abans de la compilació](build-script.md).

## Sense xarxa i segur

`--offline`, o `LUNA_OFFLINE=1`, mai no toca la xarxa: un fitxer que no és a la memòria cau de luna és l'error `E1207`. Les descàrregues fan servir només HTTPS, i un amfitrió que serveix altres bytes que els fixats al lock és l'error `E1203`, mai una actualització.

La memòria cau és privada del seu usuari: luna es refia de la clau `deps.key` i dels arbres que conté, així que han de ser teus (una clau amb permisos de grup o altres, un enllaç o un directori on tothom pot escriure és l'error `E1215`). Una memòria cau restaurada d'un treball en què no confies i compartida amb els teus builds és una decisió de refiar-se'n.

## Vegeu també

- [Configurar un projecte](config.md): els altres paràmetres de `Luna.toml`.
- [L'ordre luna](../reference/cli.md): `luna add` i `luna tidy`.
- [Luna.toml](../reference/toml.md): la taula `[dependencies]`.

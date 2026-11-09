---
title: Executa les tasques d'un projecte
order: 80
---

# Executa les tasques d'un projecte

Un projecte repeteix alguns treballs: generar un fitxer, comprovar-ho tot abans d'un commit, construir la versió final. Posa un nom a cada treball a `Luna.toml` i executa'l amb `luna task <nom>`. Luna executa les tasques una a una, sense shell, de la mateixa manera a tots els sistemes. Aquesta guia mostra com declarar tasques, unir-les, passar-los arguments i llegir un error.

## Declara una tasca

Una tasca és una taula dins de `[tasks]`, i la seva clau és el seu nom. Una tasca executa un fitxer Lua amb `script`, o el mateix luna amb `luna`:

```toml
[tasks.gen]
desc = "Write build/version.txt"
script = "scripts/gen.lua"

[tasks.test]
desc = "Run the tests"
luna = ["test"]
```

`luna = ["test"]` executa `luna test`. `script = "scripts/gen.lua"` executa `luna run scripts/gen.lua`, des de l'arrel del projecte, així que l'script veu els mateixos mòduls que el teu propi `luna run`. Una tasca té com a màxim una de les claus `script` i `luna`.

Executa `luna task` sense nom per llistar les tasques, ordenades per nom. La llista mostra la `desc` de cadascuna:

```sh
luna task
```

```text
gen   Write build/version.txt
test  Run the tests
```

Executa una tasca pel seu nom:

```sh
luna task gen
```

```text
▸ gen
```

Luna imprimeix la capçalera `▸ gen` a stderr abans de cada tasca. La tasca fa servir l'entrada i la sortida del terminal. Un nom fa servir lletres minúscules i dígits, amb `_`, `:` i `-` després del primer caràcter, i com a màxim 64 caràcters: `db:seed` i `gen-docs` són noms vàlids. Un `desc` és una sola línia de text, sense caràcters de control.

## Executa abans altres tasques

`depends` llista les tasques que s'executen abans d'aquesta, en l'ordre escrit. Una tasca amb només `depends` és un grup: ella mateixa no executa res.

```toml
[tasks.check]
desc = "Generate, then test"
depends = ["gen", "test"]
```

Cada tasca s'executa una sola vegada, encara que moltes en depenguin. Fes servir `--dry-run` per veure l'ordre sense executar res:

```sh
luna task check --dry-run
```

```text
gen
test
check
```

Un grup imprimeix la seva capçalera quan li arriba el torn, després dels seus `depends`. A l'exemple, `check` imprimeix la capçalera l'última.

## Executa diverses tasques

Dona diversos noms per executar-los en l'ordre indicat. Una tasca que ja s'ha fet en la mateixa crida no s'executa de nou, així que `luna task gen check` executa `gen` una sola vegada:

```sh
luna task gen check
```

## Passa arguments a una tasca

Posa els arguments després de `--`. Van a l'única tasca que has nomenat, mai als seus `depends`:

```sh
luna task gen -- --fast
```

Una tasca `script` els llegeix a `arg` i `...`. Una tasca `luna` els rep després dels seus propis arguments, així que `luna task test -- --filter fs` executa `luna test --filter fs`. Els arguments després de `--` necessiten exactament un nom de tasca (un nom repetit compta una vegada), i aquesta tasca ha d'executar un `script` o `luna`, no només agrupar-ne d'altres. Si no, luna imprimeix un error d'ús i acaba amb `2`.

## Defineix l'entorn

`env` afegeix variables a l'entorn de la tasca. Luna defineix `LUNA_TASK` amb el nom de la tasca a cada tasca, perquè un script pugui saber com s'ha iniciat:

```toml
[tasks.release]
desc = "Binaries for two targets"
depends = ["check"]
luna = ["build", "-t", "linux/amd64", "-t", "linux/arm64"]
env = { DEMO_RELEASE = "1" }
```

Un script llegeix la variable amb [`env.get`]:

```lua no-run
local env = require("@std.env")

print(env.get("LUNA_TASK")) --> "gen"
```

La tasca també veu les variables del procés que ha iniciat `luna task`. Una tasca no pot executar un programa del sistema. Si un treball en necessita un, inicia'l des d'un `script` amb [`@std.process`]. Luna també defineix `LUNA_TASK_STACK` amb les tasques en execució, cadascuna amb l'arrel del seu projecte, i `env` no la pot canviar ni canviar `LUNA_TASK`. Una tasca que torna a iniciar `luna task` no pot arribar a una tasca del mateix projecte que ja s'executa: luna la rebutja amb `E1002` i mostra el camí. Això protegeix de la recursió accidental, a través de luna i de `Luna.toml`; un script que esborra la variable (amb `env` o `clear_env` per al programa que inicia) queda pel seu compte.

## Llegeix un error

La primera tasca que falla atura l'execució. Luna imprimeix l'error `E1007` i acaba amb el codi de sortida de la tasca mateixa, així que un script o una feina de CI veu el mateix número:

```sh
luna task check
echo "exit code: $?"
```

```text
▸ gen
error[E1007]: task gen failed: exited with code 3
   = note: `luna --explain E1007`
exit code: 3
```

Una tasca que mata un senyal acaba l'execució amb `128` més el número del senyal. Aquests errors també tenen un codi:

| Codi | Problema |
|---|---|
| `E1001` | Un nom no és una tasca. El missatge suggereix el nom més proper. |
| `E1002` | Les tasques depenen les unes de les altres en cercle. El missatge mostra el cercle sencer. És també l'error d'una tasca que torna a iniciar `luna task` i arribaria a una tasca que ja s'executa. |
| `E1003` | `depends` anomena una tasca que no existeix. |
| `E1004` | El fitxer de `script` no existeix quan la tasca està a punt d'executar-se. |
| `E1005` | Una tasca té `script` i `luna` alhora. |
| `E1006` | Una tasca no té res a executar ni `depends`. |
| `E1007` | Una tasca ha fallat. |
| `E1008` | Un nom no compleix el patró. |

Luna comprova tota la taula `[tasks]` quan carrega `Luna.toml`, per a qualsevol ordre. Una errada d'escriptura a `depends` o un cercle és un error abans que s'executi cap tasca. Una tasca anterior pot crear un fitxer de `script`, així que un fitxer que falta és un error només quan la seva tasca està a punt d'executar-se.

## Atura amb Ctrl-C

Prem Ctrl-C per aturar una tasca. Luna envia el senyal a la tasca i a tot el que la tasca ha iniciat, i les tasques següents no s'executen. `luna task` acaba amb el mateix senyal, així que un shell mostra el codi de sortida `130` per a Ctrl-C. Una tasca pot llegir el teclat o canviar el mode del terminal: luna li dona el terminal mentre s'executa.

## Comença d'un projecte nou

`luna init` escriu una tasca `check` amb les parts `fmt`, `lint` i `test`. Executa `luna task check` abans d'un commit per comprovar el format, els lints i les proves amb una sola ordre.

## Vegeu també

- [Luna.toml](../reference/toml.md): les claus de `[tasks]`, amb els seus tipus i regles.
- [La comanda luna](../reference/cli.md): les opcions de `luna task`.
- [Configura un projecte](config.md): la resta de la configuració de `Luna.toml`.

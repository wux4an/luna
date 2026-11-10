---
title: Variables d'entorn
order: 30
---

# Variables d'entorn

Luna llegeix les variables següents. Cap no és obligatòria. Cada fila indica les comandes que les llegeixen.

## Memòria cau

| Variable | La usa | Significat |
|---|---|---|
| `LUNA_CACHE_DIR` | `luna build`, i les comandes que executen LuaLS | El directori de la memòria cau. És la primera. |
| `XDG_CACHE_HOME` | el mateix | La base de la memòria cau: la memòria cau és `$XDG_CACHE_HOME/luna`. Es fa servir quan `LUNA_CACHE_DIR` no està definida. |
| `HOME` | el mateix | La base de la memòria cau: la memòria cau és `$HOME/.cache/luna`. Es fa servir quan no n'estan definides cap de les dues anteriors. |
| `LUNA_OFFLINE` | `luna add`, `tidy`, `run`, `test` i `build` | No buida ni `0`: mai no fa servir la xarxa. Un fitxer fixat que no és a la memòria cau és l'error `E1207`. |

La memòria cau guarda el runtime de Lua compilat i els mòduls de @std compilats que reutilitza `luna build`. També guarda els fitxers que necessita LuaLS per a `luna lint`, `luna fmt`, `luna doc` i `luna lsp`. Quan no n'hi ha cap de les tres definida, aquestes comandes s'aturen amb un missatge que anomena `LUNA_CACHE_DIR` i `HOME`.

## Idioma

| Variable | La usa | Significat |
|---|---|---|
| `LUNA_LANG` | totes les comandes | L'idioma dels missatges i de l'ajuda: `en`, `es`, `pt`, `fr`, `it`, `ro` o `ca`. |
| `LC_ALL`, `LC_MESSAGES`, `LANG` | totes les comandes | L'idioma quan `LUNA_LANG` no està definida. Decideix la primera que estigui definida i no sigui buida. |

Per exemple, `LUNA_LANG=es luna --help` imprimeix l'ajuda en castellà. El codi no es tradueix: els noms de les comandes, les opcions i els codis d'error són iguals en tots els idiomes.

## Comprovacions

| Variable | La usen | Significat |
|---|---|---|
| `LUNA_LINT` | `luna build`, `luna run`, `luna test` | `off`, `0`, `false` o `no` desactiven les comprovacions del linter en aquestes comandes: el rebuig d'una compilació, i l'ajuda després d'un fracàs. `luna lint` continua executant-se. |

## Registres

| Variable | La usa | Significat |
|---|---|---|
| `LUNA_LOG` | [`@std.log`] | El nivell més baix i els nivells dels mòduls amb nom: `LUNA_LOG=debug,db=warn`. Els nivells són `trace`, `debug`, `info`, `warn`, `error` i `off`. |
| `LUNA_LOG_FORMAT` | [`@std.log`] | `text` (el valor per defecte) o `json`. |

Aquestes variables guanyen a les opcions que el programa passa a [`@std.log`]. Un programa només les pot fixar per a ell mateix, així que la persona que l'executa sempre pot veure més.

## Colors del terminal

| Variable | Significat |
|---|---|
| `NO_COLOR` | No buida: sense colors. Vegeu [no-color.org](https://no-color.org). |
| `FORCE_COLOR` | No buida: colors encara que la sortida no sigui un terminal. `0` a `3` trien la profunditat: cap, 16, 256 o 16 milions de colors. |
| `COLORTERM` | `truecolor` o `24bit`: 16 milions de colors. |
| `TERM` | `*-256color` dóna 256 colors. `dumb` no en dóna cap. |
| `COLUMNS` | L'amplada de l'ajuda, quan la sortida no és un terminal. |
| `COLORFGBG` | El color de fons, quan el terminal no l'informa. |

## Compilar luna

| Variable | La usa | Significat |
|---|---|---|
| `LUNA_JOBS` | `xmake` | El nombre de tasques paral·leles al contenidor Docker que compila luna. El valor per defecte és `2`. |

## Definides per luna

Luna defineix `LUNA_TRACE` per al seu mode `--watch` i l'elimina abans d'executar un programa. No la definiu vosaltres.

## Què no llegeix luna

Luna no executa mai un programa que trobi a `PATH`. `luna build`, `luna lint` i `luna fmt` fan servir les eines que vénen amb luna. Un programa pot trobar i executar programes de `PATH` amb [`@std.process`].

## Vegeu també

- [La comanda luna](cli.md): les opcions de cada comanda.
- [Luna.toml](toml.md): la configuració que un projecte guarda al seu propi fitxer.

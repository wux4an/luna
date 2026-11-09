---
title: Așteptări prin pcall
order: 40
---

# Așteptări prin pcall

Lua 5.1 nu poate pune pe pauză o corutină în interiorul `pcall`. Motivul este că `pcall` este o funcție C, iar un apel C nu poate fi suspendat. Luna schimbă asta. Runtime-ul ei înlocuiește `pcall`, `xpcall`, `coroutine.resume` și `coroutine.wrap`, astfel încât o pauză să treacă prin ele. Poți apela `pcall` în jurul codului care așteaptă, iar așteptarea funcționează.

Efectul se vede în corutinele obișnuite. Un yield în `pcall` trece spre apelant, iar valoarea trimisă înapoi devine rezultatul yield-ului:

```lua
local co = coroutine.create(function()
  local ok, value = pcall(coroutine.yield, "passed through pcall")
  return ok, value
end)
select(2, coroutine.resume(co)) --> "passed through pcall"
coroutine.resume(co, "resumed") --> true, true, "resumed"
```

## De ce există înlocuirea

[`@std.async`] așteaptă prin yield. Yield-ul lui poartă o marcă pe care planificatorul o recunoaște. Multe biblioteci înfășoară un apel într-un `pcall` ca să prindă erori: un handler web, un ciclu de reîncercare, un pas de curățare. Dacă un `pcall` ar opri yield-ul, fiecare așteptare din interiorul unei asemenea funcții ar eșua. Un program ar trebui atunci să știe, la fiecare apel, dacă există un `pcall` între el și planificator.

Trecerea yield-ului prin `pcall` elimină această întrebare. O funcție care așteaptă poate fi apelată de oriunde, după cum descrie [Concurența](../concepts/async.md).

## Ce este înlocuit

Înlocuirile se comportă ca originalele pentru orice, în afară de yield-uri. Erorile sunt prinse ca înainte, iar rezultatele sunt aceleași.

Limita care rămâne este cea a lui Lua însuși: un iterator apelat de o buclă `for` și o metametodă sunt apelate din C. O așteptare acolo nu poate trece, iar luna raportează eroarea în loc să blocheze.

Vezi și: [Corutine](../tour/coroutines.md) pentru noțiunile de bază despre yield și [Concurența](../concepts/async.md) pentru sarcinile construite pe ele.

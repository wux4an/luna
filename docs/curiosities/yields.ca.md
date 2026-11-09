---
title: Esperes a través de pcall
order: 40
---

# Esperes a través de pcall

Lua 5.1 no pot pausar una corrutina dins de `pcall`. La raó és que `pcall` és una funció de C, i una crida de C no es pot suspendre. Luna ho canvia. El seu runtime substitueix `pcall`, `xpcall`, `coroutine.resume` i `coroutine.wrap`, perquè una pausa passi a través d'ells. Pots cridar `pcall` al voltant de codi que espera, i l'espera funciona.

L'efecte es veu en corrutines normals. Un yield dins de `pcall` surt cap a qui l'ha cridat, i el valor enviat torna com a resultat del yield:

```lua
local co = coroutine.create(function()
  local ok, value = pcall(coroutine.yield, "passed through pcall")
  return ok, value
end)
select(2, coroutine.resume(co)) --> "passed through pcall"
coroutine.resume(co, "resumed") --> true, true, "resumed"
```

## Per què existeix la substitució

[`@std.async`] espera cedint el control amb un yield. El seu yield porta una marca que el planificador reconeix. Moltes biblioteques envolten una crida amb `pcall` per capturar errors: un gestor web, un bucle de reintents, un pas de neteja. Si un `pcall` aturés el yield, cada espera dins d'aquestes funcions fallaria. Un programa hauria de saber, a cada crida, si hi ha algun `pcall` entre ella i el planificador.

Fer passar el yield a través de `pcall` elimina aquesta pregunta. Una funció que espera es pot cridar des de qualsevol lloc, tal com descriu [Concurrència](../concepts/async.md).

## Què es substitueix

Les substitucions es comporten com les originals per a tot, excepte els yields. Els errors es capturen com abans, i els resultats són els mateixos.

El límit que queda és el de Lua mateix: un iterador cridat per un bucle `for`, i un metamètode, es criden des de C. Una espera allà no pot passar, i luna informa de l'error en lloc de quedar-se penjat.

Vegeu també: [Corrutines](../tour/coroutines.md) per als fonaments dels yields, i [Concurrència](../concepts/async.md) per a les tasques construïdes sobre ells.

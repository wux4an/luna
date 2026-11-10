---
title: Attentes à travers pcall
order: 40
---

# Attentes à travers pcall

Lua 5.1 ne peut pas suspendre une coroutine à l'intérieur de `pcall`. La raison : `pcall` est une fonction C, et un appel C ne peut pas être suspendu. Luna change cela. Son runtime remplace `pcall`, `xpcall`, `coroutine.resume` et `coroutine.wrap`, pour qu'une pause les traverse. Vous pouvez appeler `pcall` autour d'un code qui attend, et l'attente fonctionne.

L'effet est visible avec des coroutines ordinaires. Un yield dans `pcall` remonte jusqu'à l'appelant, et la valeur envoyée revient comme résultat du yield :

```lua
local co = coroutine.create(function()
  local ok, value = pcall(coroutine.yield, "passed through pcall")
  return ok, value
end)
select(2, coroutine.resume(co)) --> "passed through pcall"
coroutine.resume(co, "resumed") --> true, true, "resumed"
```

## Pourquoi ce remplacement existe

[`@std.async`] attend en cédant la main par un yield. Son yield porte une marque que l'ordonnanceur reconnaît. De nombreuses bibliothèques entourent un appel d'un `pcall` pour attraper les erreurs : un gestionnaire web, une boucle de nouvelles tentatives, une étape de nettoyage. Si un `pcall` arrêtait le yield, chaque attente dans une telle fonction échouerait. Un programme devrait alors savoir, à chaque appel, si un `pcall` se trouve entre lui et l'ordonnanceur.

Laisser le yield traverser `pcall` supprime cette question. Une fonction qui attend peut être appelée de n'importe où, comme le décrit [Concurrence](../concepts/async.md).

## Ce qui est remplacé

Les remplacements se comportent comme les originaux pour tout, sauf les yields. Les erreurs sont attrapées comme avant, et les résultats sont les mêmes.

La limite qui reste est celle de Lua lui-même : un itérateur appelé par une boucle `for`, et une métaméthode, sont appelés depuis le C. Une attente à cet endroit ne peut pas traverser, et luna signale cette erreur au lieu de bloquer.

Voir aussi : [Coroutines](../tour/coroutines.md) pour les bases des yields, et [Concurrence](../concepts/async.md) pour les tâches qui s'appuient dessus.

local list, nested = {}, {items = {}}
table.insert(list, 1)
table.insert(nested.items, "a" .. "b")
table.insert(list, 1, 0)
table.insert(list, string.rep("a", 2))

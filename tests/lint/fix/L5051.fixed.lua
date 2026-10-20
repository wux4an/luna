local list, nested = {}, {items = {}}
list[#list + 1] = 1
nested.items[#nested.items + 1] = "a" .. "b"
table.insert(list, 1, 0)
table.insert(list, string.rep("a", 2))

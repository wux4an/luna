local list = {}
table.insert(list, 1) --! L5051
table.insert(list, 1, 0)
table.insert(list, string.rep("a", 2))
local x = table.insert(list, 2)
print(x)

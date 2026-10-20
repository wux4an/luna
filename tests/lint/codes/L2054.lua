local name, n = "a", 1
print(("%s"):format(name, n)) --! L2054
print(string.format("%d", n, name, n)) --! L2054
print(("%s %d"):format(name, n))
print(string.format("%s", name, ...))
print(("%s %s"):format(name))

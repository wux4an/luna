local name, n = "a", 1
print(("%s has %d"):format(name)) --! L1053
print(("%s"):format(name, n)) --! L1053
print(string.format("%y", n)) --! L1053
print(string.format("%5.2f%%", n))
print(("%s and %s"):format(name, n))
print(string.format("%d %d", ...))
print(string.format("%s %s %s", name, unpack({1, 2})))
print(("100%%"):format())
local fmt = "%s"
print(fmt:format(name, n))

local a, b, s = 1, 2, "x"
if not (a == b) then print(1) end
local both = a and not (a ~= b)
print(s .. tostring(not (a == b)))
local mixed = not (a == b) == b
return both, mixed

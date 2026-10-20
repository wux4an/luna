local a, b = 1, 2
if not (a == b) then print(1) end --! L4050
if not (a ~= b) then print(1) end --! L4050
if not (a < b) then print(1) end
if not a then print(1) end

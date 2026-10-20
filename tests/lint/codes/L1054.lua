local int64 = require("@std.int64")
local size = int64("5000000000")
if size > 0 then print(1) end --! L1054
if 10 <= size then print(1) end --! L1054
if size == 5 then print(1) end --! L1054
if not size:le(0) then print(1) end
if size:cmp(5) == 0 then print(1) end
if size > int64(0) then print(1) end
local n = 3
if n > 0 then print(1) end

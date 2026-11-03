---
title: Read the last lines of a file
order: 40
---

# Read the last lines of a file

```lua
local fs = require("@std.fs")

assert(fs.write("app.log", "one\ntwo\nthree\nfour\nfive\n"))

local last, tail = 3, {}
for line in fs.lines("app.log") do
  tail[#tail + 1] = line
  if #tail > last then table.remove(tail, 1) end
end
for _, line in ipairs(tail) do print(line) end
```

```text
three
four
five
```

Only the last `last` lines stay in memory, so the file can be bigger than the memory of the machine. [`fs.lines`] reads one line at a time, which keeps the loop simple.

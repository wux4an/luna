---
title: Stop cleanly on Ctrl-C
order: 110
---

# Stop cleanly on Ctrl-C

```lua
local signal = require("@std.signal")

local running = true
signal.on("INT", function()
  running = false
end)

local ticks = 0
while running do
  ticks = ticks + 1
  if ticks == 3 then signal.raise("INT") end
end
print("stopped after " .. ticks .. " ticks")
```

```text
stopped after 3 ticks
```

The handler only sets a flag, so it does nothing that could fail inside a signal. The loop checks the flag on each turn, which lets the program close its files before it ends.

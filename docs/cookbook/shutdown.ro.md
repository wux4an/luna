---
title: Oprește curat la Ctrl-C
order: 110
---

# Oprește curat la Ctrl-C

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

Handler-ul doar setează un indicator, deci nu face nimic care ar putea eșua în interiorul unui semnal. Bucla verifică indicatorul la fiecare tur, ceea ce lasă programul să își închidă fișierele înainte să se termine.

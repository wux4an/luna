local count, config, t = 1, {port = 1}, {}
count = count --! L2053
config.port = config.port -- a field: copies what __index gives (an idiom)
t[1] = t[1]
count = count + 1
config.port = t.port
---@diagnostic disable-next-line: self-assignment
count = count
local g = 1
g = g --! L2053

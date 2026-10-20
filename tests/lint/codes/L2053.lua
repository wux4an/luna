local count, config, t = 1, {port = 1}, {}
count = count --! L2053
config.port = config.port --! L2053
t[1] = t[1] --! L2053
count = count + 1
config.port = t.port
---@diagnostic disable-next-line: self-assignment
count = count

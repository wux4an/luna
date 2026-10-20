local embed = require("@std.embed")
local pattern = "*.txt"
local a = embed.files(pattern) --! L1052
local b = embed.files("*.txt", pattern) --! L1052
local c = embed.file("a.txt")
local d = require("@std.embed").files("*.md")
local box = {embed = embed}
local e = box.embed.files("*.txt") --! L1052
local function later() return embed.file("b.txt") end
return {a, b, c, d, e, later}

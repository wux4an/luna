-- @std.embed in a binary: a file system, a single file, and a module in
-- lib/ that declares its own file relative to lib/.
local embed = require("@std.embed")
local banner = require("banner")

local assets = embed.files("assets")
local greeting = embed.file("assets/greeting.txt")

print(banner)
print(greeting)
for _, path in ipairs(assets:paths()) do
    local data = assert(assets:read(path))
    local sum = 0
    for i = 1, #data do sum = (sum + data:byte(i)) % 65536 end
    print(path, assets:size(path), sum)
end
for _, entry in ipairs(assert(assets:list("assets"))) do
    print(entry.name, entry.is_dir, entry.size)
end
print(assets:exists("assets/img"), assets:exists("assets/.secret"), (assets:read("nope")))

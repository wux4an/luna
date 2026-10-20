local json = require("@std.json")
local text = "{}"
print(pcall(json.decode(text))) --! L2052
print(xpcall(tostring(1), print)) --! L2052
print(pcall(json.decode, text))
local function make() return function() end end
print(pcall(make()))
local callable = setmetatable({}, {__call = function() end})
local function make_callable() return callable end
print(pcall(make_callable()))

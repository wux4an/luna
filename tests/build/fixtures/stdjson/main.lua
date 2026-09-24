-- A native @std module (json) in a binary, with and without the alias.
local json = require("@std.json")
print(require("std.json") == json)
local value = assert(json.decode('{"a":[1,2,null],"b":"ï"}'))
print(json.encode(value.a), value.b, value.a[3] == json.null)
print(select(2, json.decode("[1,")))

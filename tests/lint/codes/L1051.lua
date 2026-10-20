local async = require("@std.async")
local json = require("@std.json")
local limit = 10
async.thread(function(text) return json.decode(text) end, "1") --! L1051
async.thread(function(n) return n + limit end, 1) --! L1051
async.thread(function(text) return require("@std.json").decode(text) end, "1")
async.thread(function(n) local x = n * 2 return x end, 1)
local pool = async.threads({size = 2})
pool:run(function() return limit end) --! L1051
pool:run(function(n) return n end, 1)
local function work(n) return n + limit end --! L1051
async.thread(work, 1)
local other = {thread = function(fn) return fn end}
other.thread(function() return limit end)
local scope = async.scope()
scope:run(function() return limit end)

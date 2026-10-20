local a = require("@std.jsno") --! L1050
local b = require("std.nope") --! L1050
local c = require("@std.json")
local d = require("@std.http.server")
local e = require("std.fs")
local f = require("@std.http.nope") --! L1050
local _ = {a, b, c, d, e, f}
local core = require("@std.fs.native")
local part = require("@std.http.internal.h2")
return {core, part}

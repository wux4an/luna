local util = require("util")
local sub = require "pkg.sub"
local helper = require("helper")
local a = require("cycle_a")
local text = "require('ignored')" -- require("ignored")
print(util.name, sub.name, helper.name, a.name, string.upper("ok"))

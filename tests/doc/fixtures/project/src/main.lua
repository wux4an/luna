-- Greets the person named on the command line.
local greet = require("greet")
print(greet.hello(arg[1] or "world"))

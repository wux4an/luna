-- A project module, required as `luna run` finds it: the wrong argument
-- must be reported.
local greet = require("greet")
print(greet.hello(42))

-- luna task check: a checkpoint. The formatting, the lint of @std, every suite
-- and the bootstrap.
package.path = "./?.lua;" .. package.path
local run = require("scripts.lib.run")

local luna = run.luna()
run.must({ luna, "task", "fmt", "lint" })
run.must({ luna, "run", "tests/run.lua", "all" })
run.must({ luna, "task", "bootstrap" })

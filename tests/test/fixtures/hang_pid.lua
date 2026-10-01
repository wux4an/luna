-- Writes its pid to $LUNA_PIDFILE, then loops forever (a test file that
-- hangs, for the Ctrl-C test of tests/test/run.sh).
local fs = require("@std.fs")
assert(fs.write(assert(os.getenv("LUNA_PIDFILE")), tostring(require("@std.env").pid())))
while true do end

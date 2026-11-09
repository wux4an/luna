local fs = require("@std.fs")
assert(fs.write(os.getenv("MARKER"), tostring(require("@std.env").pid())))
require("@std.time").sleep(30)

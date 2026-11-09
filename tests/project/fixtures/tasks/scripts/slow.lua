local fs = require("@std.fs")
assert(fs.write(os.getenv("MARKER"), "started"))
require("@std.time").sleep(30)

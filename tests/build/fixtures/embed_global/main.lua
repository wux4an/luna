-- A global is not followed by the analysis: the binary must fail loudly.
E = require("@std.embed")
print(E.file("data.txt"))

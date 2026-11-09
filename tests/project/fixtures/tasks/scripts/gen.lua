local lib = require("gen_lib")
print(("gen task=%s greeting=%s source=%s arg=%s"):format(os.getenv("LUNA_TASK"), os.getenv("GREETING"),
  debug.getinfo(1, "S").source, table.concat(arg, ",")))
print(lib)

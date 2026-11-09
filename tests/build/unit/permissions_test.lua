-- luna.cmd.build.permissions (internals/specs/build-script.md): the flags,
-- what [build] allow and the flags make together, and what is granted.
local test = require("@std.test")
local permissions = require("luna.cmd.build.permissions")

test("expand: a bare --allow-run, --allow-env or --allow-read means all of them", function()
  test.eq(permissions.expand({ "--allow-run", "-q", "--allow-env", "--allow-read" }, 1),
    { "--allow-run=*", "-q", "--allow-env=*", "--allow-read=*" })
  test.eq(permissions.expand({ "--allow-run=docker", "--allow-net", "-A" }, 1),
    { "--allow-run=docker", "--allow-net", "-A" })
end)

test("expand: only up to --, and from the given position", function()
  test.eq(permissions.expand({ "build", "--allow-env", "--", "--allow-env" }, 2),
    { "build", "--allow-env=*", "--", "--allow-env" })
  test.eq(permissions.expand({ "--allow-env", "build" }, 2), { "--allow-env", "build" })
end)

test("grants: [build] allow and the flags, together", function()
  local grants = permissions.grants({ "net", "run:docker", "env:HOME", "read:/opt/sdk" }, {})
  test.eq(grants, { all = false, net = true, run = { "docker" }, env = { "HOME" }, read = { "/opt/sdk" } })
  grants = permissions.grants({ "run:docker" }, {
    allow_run = { "git,make" }, allow_env = { "*" }, allow_net = true, no_prompt = true,
  })
  test.eq(grants, { all = false, net = true, run = { "docker", "git", "make" }, env = true, read = {}, no_prompt = true })
  grants = permissions.grants({}, { allow_all = true })
  test.eq(grants.all, true)
end)

test("grants: a relative --allow-read is made absolute", function()
  local grants = permissions.grants({}, { allow_read = { "data,/abs" } })
  test.eq(grants.read[2], "/abs")
  test.ok(grants.read[1]:find("^/") and grants.read[1]:find("/data$"), grants.read[1])
end)

test("granted: all, a kind, a name, a directory (and not its lookalike)", function()
  local all = permissions.grants({}, { allow_all = true })
  test.ok(permissions.granted(all, "net"))
  test.ok(permissions.granted(all, "run", "anything"))
  local some = permissions.grants({ "env:HOME", "read:/opt/sdk", "net" }, {})
  test.ok(permissions.granted(some, "net"))
  test.ok(permissions.granted(some, "env", "HOME"))
  test.ok(not permissions.granted(some, "env", "PATH"))
  test.ok(permissions.granted(some, "read", "/opt/sdk"))
  test.ok(permissions.granted(some, "read", "/opt/sdk/lib/x.h"))
  test.ok(not permissions.granted(some, "read", "/opt/sdk2"))
  test.ok(not permissions.granted(some, "run", "docker"))
  local every = permissions.grants({}, { allow_env = { "*" } })
  test.ok(permissions.granted(every, "env", "ANY"))
end)

test("the flag and the entry that grant a permission", function()
  test.eq({ permissions.hint("env", "HOME") }, { "--allow-env=HOME", "env:HOME" })
  test.eq({ permissions.hint("net") }, { "--allow-net", "net" })
  test.eq({ permissions.hint("run", "docker") }, { "--allow-run=docker", "run:docker" })
  test.eq({ permissions.hint("read", "/etc/x") }, { "--allow-read=/etc/x", "read:/etc/x" })
end)

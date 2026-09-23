-- `luna build`: entry of the pipeline. It gets the arguments as `...`.
local cli = require("luna.build.cli")
local targets = require("luna.build.targets")
local internal = require("luna.internal")

-- User errors: message without a traceback and exit code 1. An unexpected
-- error (a bug) exits with a traceback through the runtime.
local function fail(message)
    io.stderr:write("luna build: ", message, "\n")
    os.exit(1)
end

local options, err = cli.parse({...})
if not options then
    fail(err .. "\n\n" .. cli.usage)
end
if options.help then
    io.stdout:write(cli.usage)
    return
end

local target
target, err = targets.resolve(options.target, internal.host_triple())
if not target then
    fail(err)
end

fail("the pipeline is not implemented yet (target " .. target.triple .. ")")

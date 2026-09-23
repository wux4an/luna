-- Arguments of `luna build`.
local cli = {}

cli.usage = [[
Usage: luna build <input.lua> [options]

  -o, --output <path>     output binary (default: the input without .lua, in the current directory)
  -t, --target <target>   os/arch (linux/amd64, linux/arm64, linux/rv64), arch or triple;
                          default: the host
  -O, --optimize <mode>   speed (default) | size | debug
  -v, --verbose           show each step and each compiler command
  -h, --help              show this help
]]

local MODES = {speed = true, size = true, debug = true}

local VALUED = {
    ["-o"] = "output", ["--output"] = "output",
    ["-t"] = "target", ["--target"] = "target",
    ["-O"] = "optimize", ["--optimize"] = "optimize",
}

-- args: list of strings -> options | nil, error
function cli.parse(args)
    local options = {optimize = "speed", verbose = false, help = false}
    local i = 1
    while i <= #args do
        local arg = args[i]
        local name, inline = arg:match("^(%-%-[%w-]+)=(.*)$")
        name = name or arg
        if VALUED[name] then
            local value = inline
            if value == nil then
                i = i + 1
                value = args[i]
            end
            if value == nil then
                return nil, "missing value for " .. name
            end
            options[VALUED[name]] = value
        elseif (name == "-v" or name == "--verbose") and inline == nil then
            options.verbose = true
        elseif (name == "-h" or name == "--help") and inline == nil then
            options.help = true
        elseif arg:sub(1, 1) == "-" then
            return nil, "unknown option: " .. arg
        elseif options.entry then
            return nil, "only one input file is allowed; extra: " .. arg
        else
            options.entry = arg
        end
        i = i + 1
    end

    if options.help then
        return options
    end
    if not options.entry then
        return nil, "missing input file"
    end
    if not MODES[options.optimize] then
        return nil, ("invalid optimization mode: %s (speed, size or debug)"):format(options.optimize)
    end
    return options
end

return cli

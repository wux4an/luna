-- Arguments of `luna build`.
local cli = {}

cli.usage = [[
Usage: luna build [input.lua] [options]

Without an input file, builds the project (the nearest Luna.toml upwards):
entry, output directory, optimization and targets come from its [build]
section, and the options below override them.

  -o, --output <path>     output binary (default: dist/<name> in a project, the input
                          without .lua in the current directory otherwise); one target only
  -t, --target <target>   os/arch (linux/amd64, linux/arm64, linux/rv64), arch or triple;
                          can be repeated; default: the host
  -O, --optimize <mode>   speed (default) | size | debug
  -q, --quiet             no build report
  -v, --verbose           show each step and each compiler command
  -h, --help              show this help
]]

local MODES = {speed = true, size = true, debug = true}

local VALUED = {
    ["-o"] = "output", ["--output"] = "output",
    ["-O"] = "optimize", ["--optimize"] = "optimize",
}

local TARGET = {["-t"] = true, ["--target"] = true}

-- args: list of strings -> options | nil, error
-- options: {entry?, output?, optimize?, targets = {...}, quiet, verbose, help}
function cli.parse(args)
    local options = {targets = {}, verbose = false, quiet = false, help = false}
    local i = 1
    while i <= #args do
        local arg = args[i]
        local name, inline = arg:match("^(%-%-[%w-]+)=(.*)$")
        name = name or arg
        if VALUED[name] or TARGET[name] then
            local value = inline
            if value == nil then
                i = i + 1
                value = args[i]
            end
            if value == nil then
                return nil, "missing value for " .. name
            end
            if TARGET[name] then
                options.targets[#options.targets + 1] = value
            else
                options[VALUED[name]] = value
            end
        elseif (name == "-v" or name == "--verbose") and inline == nil then
            options.verbose = true
        elseif (name == "-q" or name == "--quiet") and inline == nil then
            options.quiet = true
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
    if options.optimize and not MODES[options.optimize] then
        return nil, ("invalid optimization mode: %s (speed, size or debug)"):format(options.optimize)
    end
    return options
end

return cli

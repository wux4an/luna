-- Arguments of `luna test`.
local cli = {}

cli.usage = [[
Usage: luna test [paths...] [options]

Runs the tests (@std.test) of the given files and directories; without
paths, it searches the current directory. In a directory it looks for
test_*.lua and *_test.lua, recursively and without entering hidden
directories. A file given explicitly runs even if it does not match.
Each file runs in its own process, as with `luna run`.

  --filter <pattern>  run only the tests whose full name
                      ("group > test") matches the Lua pattern
  -h, --help          show this help
]]

-- Options with a value. --file and --report are internal: with them luna
-- test runs a single file in a child process (luna.test.child).
local VALUED = {["--filter"] = "filter", ["--file"] = "file", ["--report"] = "report"}

-- args: list of strings -> options | nil, error
function cli.parse(args)
    local options = {paths = {}, help = false}
    local i = 1
    while i <= #args do
        local arg = args[i]
        local name, inline = arg:match("^(%-%-[%w-]+)=(.*)$")
        name = name or arg
        if name == "-h" or name == "--help" then
            options.help = true
        elseif VALUED[name] then
            local value = inline
            if not value then
                i = i + 1
                value = args[i]
            end
            if not value then
                return nil, name .. " needs a value"
            end
            options[VALUED[name]] = value
        elseif arg:sub(1, 1) == "-" and arg ~= "-" then
            return nil, "unknown option: " .. arg
        else
            options.paths[#options.paths + 1] = arg
        end
        i = i + 1
    end
    if (options.file == nil) ~= (options.report == nil) then
        return nil, "--file and --report go together"
    end
    return options
end

return cli

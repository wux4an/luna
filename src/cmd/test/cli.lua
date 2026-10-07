-- Arguments of `luna test`.
local cli = {}

cli.usage = [[
Usage: luna test [paths...] [options]

Runs the tests (@std.test) of the given files and directories; without
paths, the [test] paths of the project (the nearest Luna.toml upwards), or
the current directory outside a project. In a directory it looks for
test_*.lua and *_test.lua, recursively and without entering hidden
directories. A file given explicitly runs even if it does not match.
Each file runs in its own process, as with `luna run`.

  --filter <pattern>  run only the tests whose full name
                      ("group > test") matches the Lua pattern
  -j, --jobs <n>      files in parallel (default: [test] jobs, or the cores)
  --timeout <s>       kill a file after s seconds, 0 = never (default: [test]
                      timeout, or 60)
  --watch             keep running: after the first run, re-run the test files
                      that load a changed file (and new test files)
  --clear             with --watch, clear the screen before each run
  --update-snapshots  rewrite the snapshots (test.snapshot) that differ
  --bench             run the benchmarks (*_bench.lua, bench_*.lua; @std.bench)
                      instead of the tests, one file at a time
  -h, --help          show this help
]]

-- Options with a value. --file and --report are internal: with them luna
-- test runs a single file in a child process (luna.cmd.test.child).
local VALUED = {
    ["--filter"] = "filter", ["--file"] = "file", ["--report"] = "report",
    ["-j"] = "jobs", ["--jobs"] = "jobs", ["--timeout"] = "timeout",
}

-- Numeric options: a whole number, 0 or more.
local WHOLE = {jobs = "-j: must be a whole number, 0 or more",
               timeout = "--timeout: must be a whole number of seconds, 0 or more"}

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
        elseif name == "--watch" then
            options.watch = true
        elseif name == "--clear" then
            options.clear = true
        elseif name == "--update-snapshots" then
            options.update_snapshots = true
        elseif name == "--bench" then
            options.bench = true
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
    for key, message in pairs(WHOLE) do
        if options[key] ~= nil then
            local number = tonumber(options[key])
            if not number or number < 0 or number ~= math.floor(number) then
                return nil, message
            end
            options[key] = number
        end
    end
    if options.clear and not options.watch then
        return nil, "--clear needs --watch"
    end
    if options.bench and (options.watch or options.update_snapshots) then
        return nil, "--bench runs alone (no --watch or --update-snapshots)"
    end
    if (options.file == nil) ~= (options.report == nil) then
        return nil, "--file and --report go together"
    end
    return options
end

return cli

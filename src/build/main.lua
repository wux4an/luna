-- `luna build`: entry of the pipeline. It gets the arguments as `...`.
--   arguments -> target -> modules (bytecode) -> @std.embed files -> cached
--   runtime and native @std objects -> main.c -> link
local cli = require("luna.build.cli")
local codegen = require("luna.build.codegen")
local embed = require("luna.build.embed")
local resolve = require("luna.build.resolve")
local runtime = require("luna.build.runtime")
local targets = require("luna.build.targets")
local internal = require("luna.internal")

-- User errors: message without a traceback and exit code 1. An unexpected
-- error (a bug) exits with a traceback through the runtime.
local function fail(message)
    io.stderr:write("luna build: ", message, "\n")
    os.exit(1)
end

local function basename(file)
    return file:match("([^/]+)$") or file
end

local function directory(file)
    return file:match("^(.*)/[^/]*$") or "."
end

local function without_dot_slash(file)
    return (file:gsub("^%./", ""))
end

-- Link: C flags of the mode + the link ones. speed/size remove unused
-- sections and the symbols; debug keeps everything.
local LDFLAGS = {
    speed = {"-Wl,--gc-sections", "-s"},
    size = {"-Wl,--gc-sections", "-s"},
    debug = {},
}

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

local output = options.output or (basename(options.entry):gsub("%.lua$", ""))
if without_dot_slash(output) == without_dot_slash(options.entry) then
    fail(("the output would overwrite the input (%s); choose another one with -o"):format(output))
end

local program
program, err = resolve.program(options.entry)
if not program then
    fail(err)
end
for _, warning in ipairs(program.warnings) do
    io.stderr:write("luna build: warning: ", warning, "\n")
end

-- Files declared with @std.embed.
program.embed, err = embed.resolve(program)
if not program.embed then
    fail(err)
end

-- The runtime and, from @std, only the native modules the program uses.
local objects = {}
local object
object, err = runtime.object(target, options.optimize, {verbose = options.verbose})
if not object then
    fail(err)
end
objects[1] = object
for _, name in ipairs(program.natives) do
    object, err = runtime.std_object(name, target, options.optimize, {verbose = options.verbose})
    if not object then
        fail(err)
    end
    objects[#objects + 1] = object
end

-- main.c in a work directory of this process; the binary is written next
-- to the output and published with rename: a failure never leaves a
-- partial binary.
local work = ("%s/tmp/%d-link"):format(assert(runtime.cache_dir()), internal.pid())
local ok, mkdir_err = internal.mkdir_p(work)
if not ok then
    fail(mkdir_err)
end
local main_c = work .. "/main.c"
local handle = assert(io.open(main_c, "wb"))
handle:write(codegen.main_c(program))
handle:close()

-- The output's directory is created if missing (dist/ in a new project).
ok, mkdir_err = internal.mkdir_p(directory(output))
if not ok then
    fail(mkdir_err)
end
local temporary = ("%s/.%s.luna-%d"):format(directory(output), basename(output), internal.pid())
local link = {"cc", "--target=" .. target.triple}
for _, flag in ipairs(runtime.CFLAGS[options.optimize]) do link[#link + 1] = flag end
link[#link + 1] = "-I" .. runtime.source_dir()
link[#link + 1] = "-std=gnu23" -- #embed; only main.c is compiled here
link[#link + 1] = main_c
for _, file in ipairs(objects) do link[#link + 1] = file end
link[#link + 1] = "-o"
link[#link + 1] = temporary
for _, flag in ipairs(LDFLAGS[options.optimize]) do link[#link + 1] = flag end
if options.verbose then
    io.stderr:write("luna ", table.concat(link, " "), "\n")
end

local linked = internal.run({link}, 1)
os.remove(main_c)
os.remove(work)
if not linked then
    os.remove(temporary)
    fail("link failed (see the error above)")
end
local renamed, rename_err = os.rename(temporary, output)
if not renamed then
    os.remove(temporary)
    fail(rename_err)
end

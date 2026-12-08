-- Tells `luna build` what a project needs before it is built: the script
-- `build.lua` at the root of a project (Cargo's `build.rs`) generates Lua
-- modules and files, compiles C, and runs tools, then the normal build goes
-- on with what it made.
--
-- The module exists only inside `build.lua`: anywhere else, requiring it
-- raises an error. The script runs in a sandbox, with no network and no
-- programs but luna and the ones it built, unless a permission allows it
-- (`[build] allow` in `Luna.toml`, or `--allow-*` flags).
--
-- # Examples
--
-- ```lua no-run
-- build.module("version", ("return %q"):format(build.package.version))
-- if build.target.os == "linux" then
--   build.module("platform", 'return "linux"')
-- end
-- ```
--
-- # Topics
--
-- ## What the script knows
-- - [`target`]
-- - [`host`]
-- - [`mode`]
-- - [`root`]
-- - [`out`]
-- - [`package`]
-- - [`jobs`]
--
-- ## What the script does
-- - [`cc`]
-- - [`archive`]
-- - [`native`]
-- - [`executable`]
-- - [`run`]
-- - [`fetch`]
-- - [`install`]
-- - [`env`]
-- - [`input`]
-- - [`summary`]
-- - [`warn`]
-- - [`fail`]

-- (Developer note: the functions talk to the process that runs the script,
-- luna.cmd.build.child; internals/specs/build-script.md.)
local host = package.loaded["luna.build.host"]
if not host then
  error("@std.build exists only in build.lua", 2)
end

---@class std.build
local build = {}

---A machine's system and processor.
---@class std.build.platform
---@field os string the operating system, as `"linux"`
---@field arch string the processor, as `"x86_64"` or `"aarch64"`
---@field triple string the target triple, as `"x86_64-unknown-linux-musl"`

--- The platform the program is built for.
---
--- This is what the program runs on: use it, not [`host`], to shape what
--- the program contains. `luna build -t linux/arm64` gives `arch` as
--- `"aarch64"`.
---
--- # Examples
---
--- ```lua no-run
--- if build.target.os == "linux" then
---   build.module("platform", 'return "linux"')
--- end
--- ```
---@type std.build.platform
build.target = nil

--- The platform that runs the build and the script.
---
--- The same as [`target`] unless the build cross-compiles.
---
--- # Examples
---
--- ```lua no-run
--- build.module("built_on", ("return %q"):format(build.host.triple))
--- ```
---@type std.build.platform
build.host = nil

--- What the build optimizes for: `"speed"`, `"size"` or `"debug"`.
---
--- `luna run` and `luna test` always build in `"debug"`.
---
--- # Examples
---
--- ```lua no-run
--- build.module("mode", ("return %q"):format(build.mode))
--- ```
---@type "speed"|"size"|"debug"
build.mode = nil

--- The project's root directory, as an absolute path.
---
--- # Examples
---
--- ```lua no-run
--- print(build.root)
--- ```
---@type string
build.root = nil

--- The directory the script writes to, as an absolute path.
---
--- It is made by luna, once for each target and mode, and it is the only
--- place the script can write.
---
--- # Examples
---
--- ```lua no-run
--- local fs = require("@std.fs")
--- assert(fs.write(build.out .. "/notes.txt", "hello"))
--- ```
---@type string
build.out = nil

--- The `[package]` table of `Luna.toml`: `name`, `version` and `description`.
---
--- # Examples
---
--- ```lua no-run
--- build.module("version", ("return %q"):format(build.package.version))
--- ```
---@type {name: string, version: string, description: string?}
build.package = nil

--- How many jobs the script may run at once.
---
--- # Examples
---
--- ```lua no-run
--- print(build.jobs)
--- ```
---@type integer
build.jobs = nil

--- Adds a Lua module to the program, generated from `source`.
---
--- `require(name)` finds it in `luna run`, `luna test` and a built binary
--- alike, with the chunk name `@build/<name>.lua`.
---
--- # Examples
---
--- ```lua no-run
--- build.module("version", ("return %q"):format(build.package.version))
--- ```
---
--- # Raises
---
--- Raises if `name` is not dotted identifiers (such as `tools.names`) or
--- starts with `luna` or `std`, if `source` is not a string, or if the
--- script already generated a module with that name. A module that has the
--- name of one in the project's sources is an error when the build goes on.
---@param name string the module name
---@param source string the Lua source of the module
function build.module(name, source)
  host.module(name, source)
end

--- Writes a file the program can embed.
---
--- `@std.embed` finds it as `@build/<path>`.
---
--- # Examples
---
--- ```lua no-run
--- build.file("banner.txt", "built by luna")
--- -- in the program: embed.file("@build/banner.txt")
--- ```
---
--- # Raises
---
--- Raises if `path` is not a relative path without `.` or `..` parts, or if
--- `content` is not a string.
---@param path string the file's path, relative
---@param content string the file's content
function build.file(path, content)
  host.file(path, content)
end

---What `cc` compiles, and how.
---@class std.build.cc_options
---@field sources string[] the C and C++ files, relative to the project's root (`.cc`, `.cpp` and `.cxx` are C++)
---@field defines? string[] macros, as `"FAST=1"` or `"DEBUG"`
---@field includes? string[] include directories, relative to the project's root, or `build.out` (what the script wrote there)
---@field flags? string[] more compiler flags
---@field std? string the language standard, as `"c11"` or `"c++20"`
---@field host? boolean compile for the machine that runs the build, not for the target (default `false`); for tools

---What `executable` links.
---@class std.build.executable_options
---@field name string the file's name in [`out`]
---@field objects string[] what `cc` and `archive` returned
---@field libraries? string[] libraries of the target, as `"m"`
---@field flags? string[] more linker flags
---@field host? boolean link for the machine that runs the build (default `false`)

--- Compiles C and C++ with luna's own compiler.
---
--- It builds for the program's target, or with `host = true` for the machine
--- that runs the build (a tool the script runs). Objects are cached by what
--- the compiler reads, so the same sources compile once; luna adds the flags
--- that keep the result reproducible, and Lua's headers (`lua.h`) are found.
--- What a source includes is an input of the script: a changed header
--- runs it again.
---
--- # Examples
---
--- ```lua no-run
--- local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
--- build.native("fast", objects)
--- ```
---
--- # Raises
---
--- Raises if `spec` is not valid or if the compiler fails (the build stops
--- with the compiler's messages).
---@param spec std.build.cc_options
---@return string[] objects the compiled objects, to give to `archive`, `native` or `executable`
function build.cc(spec)
  return host.cc(spec)
end

--- Makes a static archive of objects, in [`out`].
---
--- # Examples
---
--- ```lua no-run
--- local objects = build.cc({ sources = { "c/a.c", "c/b.c" } })
--- local archive = build.archive("ab", objects)
--- ```
---
--- # Raises
---
--- Raises if `name` is not a plain name, if `objects` holds something that
--- `cc` or `archive` did not return, or if the archiver fails.
---@param name string the archive is `lib<name>.a`
---@param objects string[] what `cc` and `archive` returned
---@return string path the archive
function build.archive(name, objects)
  return host.archive(name, objects)
end

--- Declares a native module made of objects.
---
--- The program requires it as `require(name)`, as it requires a native
--- `@std` module: `luaopen_<name>` (dots become underscores) is its
--- entry. It is linked only into a program that requires it.
---
--- # Examples
---
--- ```lua no-run
--- build.native("fast", build.cc({ sources = { "c/fast.c" } }))
--- -- in the program: local fast = require("fast")
--- ```
---
--- # Raises
---
--- Raises if `name` is not a module name or if `objects` holds something
--- that `cc` or `archive` did not return. A name used twice in the script
--- is an error (E1107).
---@param name string the module's name
---@param objects string[] what `cc` and `archive` returned
function build.native(name, objects)
  host.native(name, objects)
end

--- Links an executable, in [`out`].
---
--- It is a static program made with luna's linker: a tool for the script
--- (`host = true`) or a C program of its own.
---
--- # Examples
---
--- ```lua no-run
--- local objects = build.cc({ sources = { "c/tool.c" }, host = true })
--- local tool = build.executable({ name = "tool", objects = objects, host = true })
--- ```
---
--- # Raises
---
--- Raises if `spec` is not valid or if the linker fails.
---@param spec std.build.executable_options
---@return string path the executable
function build.executable(spec)
  return host.executable(spec)
end

---What `run` returns when the program ended well.
---@class std.build.run_result
---@field code integer the exit status, `0`
---@field stdout string what the program wrote to its standard output
---@field stderr string what it wrote to its standard error

---What `run` may be given besides the arguments.
---@class std.build.run_options
---@field inputs? string[] files only the program reads, relative to the project's root: a change runs the script again
---@field cwd? string the program's directory, in the project or [`out`] (default: the project's root)

--- Runs a program, with no shell.
---
--- The program is `"luna"` itself, one the script built (what `executable`
--- returned), or a program of the host granted by `run:<name>` (the
--- `--allow-run=<name>` flag, or `allow` in `Luna.toml`, or a prompt); it
--- is found on the `PATH` of the command that runs the build (on Windows
--- `name` also finds `name.exe`, and `run:<name>` grants both). It starts
--- with an empty environment, and its output is returned, not printed.
--- Files it reads that the script does not are `opts.inputs`.
---
--- # Examples
---
--- ```lua no-run
--- local tool = build.executable({ name = "gen", objects = build.cc({ sources = { "c/gen.c" }, host = true }), host = true })
--- local result = assert(build.run(tool, { "--table" }, { inputs = { "data.csv" } }))
--- build.module("table", "return " .. string.format("%q", result.stdout))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `permission`: a host program that is not granted (E1102).
--- - `not_found`: a granted program that is not on the `PATH`.
--- - `exit`: the program ended with a status other than 0, or by a signal; the message has its error output.
---
--- # Raises
---
--- Raises if `program` is a path that is none of the above, or the arguments are not strings.
---@param program string `"luna"`, what `executable` returned, or a program's name
---@param args? string[] its arguments
---@param opts? std.build.run_options
---@return std.build.run_result? result
---@return string? message why it failed
---@return string? code a stable code, see Errors
function build.run(program, args, opts)
  return host.run(program, args, opts)
end

---What `fetch` downloads, and checks.
---@class std.build.fetch_options
---@field url string an `http`, `https` or `file` URL
---@field sha256 string the file's SHA-256, 64 hexadecimal digits; nothing is used before it matches
---@field extract? boolean|{strip?: integer} unpack an archive (tar or zip, safely) and return its directory; `strip` drops leading components

--- Downloads a file once, into luna's cache, and checks its hash.
---
--- The hash is checked before anything uses the bytes, and the file is kept
--- under it: a second call, or a second project, does not download again.
--- An `http` or `https` URL needs the `net` permission; a `file` URL
--- outside the project needs `read` for its directory. A hash that does not
--- match stops the build (E1109).
---
--- # Examples
---
--- ```lua no-run
--- local dir = assert(build.fetch({
---   url = "https://example.org/lib-1.2.tar.gz",
---   sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
---   extract = { strip = 1 },
--- }))
--- local objects = build.cc({ sources = { "c/glue.c" }, includes = { "c" } })
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `permission` when the access is not
--- granted, or the code of the failed download.
---
--- # Raises
---
--- Raises if `spec` is not valid.
---@param spec std.build.fetch_options
---@return string? path the file, or the directory of its content with `extract`
---@return string? message why it failed
---@return string? code a stable code, see Errors
function build.fetch(spec)
  return host.fetch(spec)
end

--- Copies a file the script made to the command's output.
---
--- `luna build` puts it in `dist/` (or the directory of `-o`) under `dest`.
--- It is how a project with no Lua entry (`[build] entry = false`)
--- delivers what it built.
---
--- # Examples
---
--- ```lua no-run
--- local tool = build.executable({ name = "tool", objects = build.cc({ sources = { "c/tool.c" } }) })
--- build.install(tool, "bin/tool")
--- ```
---
--- # Raises
---
--- Raises if `path` is not a file the script built or wrote in [`out`], or
--- `dest` is not a relative path without `.` or `..` parts.
---@param path string the file
---@param dest string where it goes, relative to the output directory
function build.install(path, dest)
  host.install(path, dest)
end

--- Returns the value of an environment variable, or `nil` if it is not set.
---
--- The script starts with an empty environment: this reads the variables
--- of the command that runs the build. The variable becomes an input of the
--- script, so a change of its value runs the script again.
---
--- # Examples
---
--- ```lua no-run
--- local flavor = build.env("FLAVOR") or "plain"
--- build.module("flavor", ("return %q"):format(flavor))
--- ```
---@param name string the variable's name
---@return string? value the value, or `nil` if the variable is not set
function build.env(name)
  return host.env(name)
end

--- Declares a file that only a tool reads, as an input of the script.
---
--- A change of what the script reads through `@std.fs` runs the script
--- again on its own. A file that only a program reads, such as a schema a
--- generator takes, needs this.
---
--- # Examples
---
--- ```lua no-run
--- build.input("schema.sql")
--- ```
---
--- # Raises
---
--- Raises if `path` is not a string or is a directory. A file that does not
--- exist is an input too: creating it runs the script again.
---@param path string the file, relative to the project's root
function build.input(path)
  host.input(path)
end

---What a build script made, for the last line of the build.
---@class std.build.summary_options
---@field made string what the script made, as `"site"`
---@field count? integer how many, as `#pages`
---@field unit? string what `count` counts, as `"pages"`
---@field into? string the directory it went to, as `"dist"`
---@field link? string a file or address to open, written under the line
---@field message? string the whole line, with the fields as `{made}`, `{count}`, `{unit}`, `{into}` and `{link}`

--- Says what the script made: luna writes it as the last line of the build, in its own style and language.
---
--- Without `message`, the line is built from the fields (`built site: 12 pages in dist`). With it, the
--- project's sentence replaces luna's, and the fields fill its `{braces}`. Text may be painted with
--- @std.color: pass the depth (`color.paint("12", {fg = "green"}, 16)`), since the script cannot ask the
--- terminal. Colors reach a terminal and nothing else does: they are dropped when the output is a pipe,
--- and every other control character is dropped always.
---
--- It is data and needs no permission. A script calls it once; without it, a build that only installs
--- files says how many, in the same style.
---
--- # Examples
---
--- ```lua no-run
--- local color = require("@std.color")
--- build.summary({
---   made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html",
---   message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
--- })
--- ```
---
--- # Raises
---
--- Raises if `made` is missing, a field is not text (`count` is a whole number), the table has another
--- key, `message` names something that is not a field, or the script already called it.
---@param spec std.build.summary_options
function build.summary(spec)
  host.summary(spec)
end

--- Reports a problem and goes on.
---
--- The message is printed with the script's line, after the script ends.
---
--- # Examples
---
--- ```lua no-run
--- build.warn("the table is empty")
--- ```
---@param message string what is wrong
function build.warn(message)
  host.warn(message)
end

--- Stops the build with an error.
---
--- The message is printed with the script's line.
---
--- # Examples
---
--- ```lua no-run
--- build.fail("a library is missing")
--- ```
---@param message string what is wrong
function build.fail(message)
  host.fail(message)
end

return build

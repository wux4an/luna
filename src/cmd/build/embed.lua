-- @std.embed at build time (docs/specs/std-embed.md): from the declarations
-- found by resolve to the files that go into the binary.
local fs = require("@std.fs")
local internal = require("luna.internal")
local t = require("luna.cmd.lib.i18n")

local embed = {}

-- #embed "..." takes a header-name: no escape sequences, so paths with
-- quotes, backslashes or control characters cannot be written in it.
local function unsupported(path)
    return path:find('["\\%c]') ~= nil
end

-- program: the result of luna.cmd.build.resolve.program
-- -> {files = {{path (absolute), size}, ...}, decls = {{chunkname, patterns,
--    entries = {{path, file (index in files)}, ...}}, ...}} | nil, error
function embed.resolve(program)
    local result = {files = {}, decls = {}}
    local index_of = {}
    for _, decl in ipairs(program.embeds) do
        local where = ("%s:%d: "):format(decl.file, decl.line)
        for _, pattern in ipairs(decl.patterns) do
            if pattern:find("\n", 1, true) then
                return nil, where .. ("embed.%s: "):format(decl.kind) .. t("invalid pattern {pattern}", {pattern = ("%q"):format(pattern)}), "E0501"
            end
        end
        local paths, err = internal.embed_match(decl.dir, decl.patterns)
        if not paths then
            return nil, where .. ("embed.%s: %s"):format(decl.kind, err), "E0504"
        end
        if decl.kind == "file" and #paths ~= 1 then
            return nil, where .. "embed.file: " .. t("pattern {pattern} matches {n} files", {pattern = ('"%s"'):format(decl.patterns[1]), n = #paths}), "E0502"
        end
        local entries = {}
        for _, path in ipairs(paths) do
            local absolute, real_err = fs.realpath(decl.dir .. "/" .. path)
            if not absolute then
                return nil, where .. real_err, "E0504"
            end
            if unsupported(absolute) then
                return nil, where .. ("embed.%s: %s: "):format(decl.kind, absolute) .. t("unsupported character in the path"), "E0503"
            end
            if not index_of[absolute] then
                result.files[#result.files + 1] = {path = absolute, size = assert(fs.stat(absolute)).size}
                index_of[absolute] = #result.files
            end
            entries[#entries + 1] = {path = path, file = index_of[absolute]}
        end
        result.decls[#result.decls + 1] = {chunkname = decl.chunkname, patterns = decl.patterns, entries = entries}
    end
    return result
end

return embed

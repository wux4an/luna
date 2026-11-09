-- @std.embed at build time (internals/specs/std-embed.md): from the declarations
-- found by resolve to the files that go into the binary.
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local embed = {}

-- #embed "..." takes a header-name: no escape sequences, so paths with
-- quotes, backslashes or control characters cannot be written in it.
local function unsupported(path)
  return path:find('["\\%c]') ~= nil
end

local BUILD_PREFIX = "@build/"

-- program: the result of luna.cmd.build.resolve.program; files: the
-- directory of what build.lua generated (`@build/<path>`), or nil
-- -> {files = {{path (absolute), size}, ...}, decls = {{chunkname, patterns,
--    entries = {{path, file (index in files)}, ...}}, ...}} | nil, error
function embed.resolve(program, files)
  local result = { files = {}, decls = {} }
  local index_of = {}
  for _, decl in ipairs(program.embeds) do
    local where = ("%s:%d: "):format(decl.file, decl.line)
    for _, pattern in ipairs(decl.patterns) do
      if pattern:find("\n", 1, true) then
        return nil,
          where ..
          ("embed.%s: "):format(decl.kind) .. t("invalid pattern {pattern}", { pattern = ("%q"):format(pattern) }),
          "E0501"
      end
    end
    -- Patterns of `@build/`: relative to what build.lua generated.
    local dir, patterns = decl.dir, decl.patterns
    local generated = 0
    for _, pattern in ipairs(patterns) do
      if pattern:sub(1, #BUILD_PREFIX) == BUILD_PREFIX then generated = generated + 1 end
    end
    if generated > 0 then
      if generated ~= #patterns then
        return nil, where .. ("embed.%s: "):format(decl.kind)
          .. t("patterns of @build/ and of the sources cannot be mixed in one call"), "E0501"
      end
      if not files then
        return nil, where .. ("embed.%s: "):format(decl.kind)
          .. t("@build/ needs a build script that generates files (build.lua)"), "E0504"
      end
      dir, patterns = files, {}
      for i, pattern in ipairs(decl.patterns) do patterns[i] = pattern:sub(#BUILD_PREFIX + 1) end
    end
    local paths, err = internal.embed_match(dir, patterns)
    if not paths then
      return nil, where .. ("embed.%s: %s"):format(decl.kind, err), "E0504"
    end
    if decl.kind == "file" and #paths ~= 1 then
      return nil,
        where ..
        "embed.file: " ..
        t("pattern {pattern} matches {n} files", { pattern = ('"%s"'):format(decl.patterns[1]), n = #paths }), "E0502"
    end
    local entries = {}
    for _, path in ipairs(paths) do
      local absolute, real_err = fs.realpath(dir .. "/" .. path)
      if not absolute then
        return nil, where .. real_err, "E0504"
      end
      if unsupported(absolute) then
        return nil, where .. ("embed.%s: %s: "):format(decl.kind, absolute) .. t("unsupported character in the path"),
          "E0503"
      end
      if not index_of[absolute] then
        result.files[#result.files + 1] = { path = absolute, size = assert(fs.stat(absolute)).size }
        index_of[absolute] = #result.files
      end
      entries[#entries + 1] = { path = path, file = index_of[absolute] }
    end
    result.decls[#result.decls + 1] = { chunkname = decl.chunkname, patterns = decl.patterns, entries = entries }
  end
  return result
end

return embed

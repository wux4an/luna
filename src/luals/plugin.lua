-- luna's plugin for LuaLS (internals/specs/luals.md), installed as
-- lib/luna/tools/luals/luna/plugin.lua and run inside LuaLS, not luna.
-- `require("std.x")` is `require("@std.x")`, as luna's runtime aliases it;
-- both resolve here, from the library next to this file
-- (luna/library/@std/x.lua), whatever the project's module paths. Internal
-- parts have no `std.` alias.
--
-- @std.build exists only in build.lua (internals/specs/build-script.md,
-- decision 6): its annotations are library/@luna/build.lua, `@std.build`
-- resolves to nothing everywhere, and in the build script alone
-- (`--build-script=<path relative to the workspace>` in the arguments) the
-- literal "@std.build" is read as "@luna.build".
--
-- Checking luna's own @std (`--std-source=<src/std>` in its arguments),
-- the modules resolve to their sources (`@std.fs` -> fs/fs.lua,
-- `@std.http.server` -> http/server.lua) and luna gives no library: LuaLS
-- sees each module once.
local furi = require("file-uri")

-- (Windows: LuaLS may give the file's name with backslashes)
local here = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/[^/]*$")
local LIBRARY = here .. "/library"

local _, _, args = ...
local SOURCE, BUILD_SCRIPT
for _, arg in ipairs(type(args) == "table" and args or {}) do
  SOURCE = type(arg) == "string" and arg:match("^%-%-std%-source=(.+)$") or SOURCE
  BUILD_SCRIPT = type(arg) == "string" and arg:match("^%-%-build%-script=(.+)$") or BUILD_SCRIPT
end
-- For luna's lints (luna.lint), which ask where @std lives.
package.loaded["luna.std_source"] = SOURCE or false

-- The file of @std's module `module` (`fs`, `http.server`), or nil.
local function std_file(module)
  if not module:match("^[%w_]+$") and not module:match("^[%w_]+%.[%w_.]*[%w_]$") or module:find("..", 1, true) then
    return nil
  end
  local file
  if SOURCE then
    local first, rest = module:match("^([%w_]+)%.?(.*)$")
    file = SOURCE .. "/" .. first .. "/" .. (rest == "" and first or rest:gsub("%.", "/")) .. ".lua"
  else
    file = LIBRARY .. "/@std/" .. module:gsub("%.", "/") .. ".lua"
  end
  local handle = io.open(file, "rb")
  if not handle then return nil end
  handle:close()
  return file
end

---@diagnostic disable-next-line: lowercase-global
function ResolveRequire(_, name)
  if name == "@luna.build" then
    local file = LIBRARY .. "/@luna/build.lua"
    return { furi.encode(file) }
  end
  if name == "@std.build" or name == "std.build" then return nil end
  local alias = name:match("^std%.(.+)$")
  -- `std.x`: names only, and never an internal part (those have no std.
  -- alias: only @std code may require them, as @std.x.internal.y).
  if alias and ("." .. alias .. "."):find(".internal.", 1, true) then return nil end
  -- `@std.x` too: LuaLS would look for `@std/x.lua` along runtime.path,
  -- which a project's module paths (`src/?.lua`) do not lead to.
  local module = alias or name:match("^@std%.(.+)$")
  local file = module and std_file(module)
  return file and { furi.encode(file) } or nil
end

-- @std.template's files (`.lt`, internals/specs/luna-lsp.md): LuaLS reads them
-- as the chunk the template compiles to, given as edits of the template
-- (its pieces that are not the template's own code), so LuaLS maps every
-- position back to the template. The translator is @std.template's own,
-- installed with the library. A template that does not translate (an
-- unclosed tag) is given as its line breaks only: LuaLS would read its
-- HTML as Lua. luna lsp reports the template's own error.
local translator
local function chunk_of(text, name)
  if translator == nil then
    local file = SOURCE and SOURCE .. "/template/internal/translate.lua"
      or LIBRARY .. "/@std/template/internal/translate.lua"
    local ok, loaded = pcall(dofile, file)
    translator = ok and loaded or false
  end
  return translator and translator.chunk(text, name)
end

---@diagnostic disable-next-line: lowercase-global
function OnSetText(uri, text)
  if BUILD_SCRIPT and not uri:match("%.lt$") then
    -- The workspace's script, exactly: another file with the same name
    -- (tools/build.lua) is an ordinary file.
    local path = furi.decode(uri)
    local found, workspace = pcall(require, "workspace")
    local root_uri = found and workspace.getRootUri(uri)
    local root = root_uri and furi.decode(root_uri)
    -- (Windows: the same file may come with either slash and a drive in either case)
    local function same(a, b)
      a, b = a:gsub("\\", "/"), b:gsub("\\", "/")
      if package.config:sub(1, 1) == "\\" then a, b = a:lower(), b:lower() end
      return a == b
    end
    if path and root and same(path, root:gsub("/$", "") .. "/" .. BUILD_SCRIPT) then
      local edits, init = {}, 1
      while true do
        local first, last = text:find("[\"']@?std%.build[\"']", init)
        if not first then break end
        edits[#edits + 1] = { start = first + 1, finish = last - 1, text = "@luna.build" }
        init = last + 1
      end
      return #edits > 0 and edits or nil
    end
  end
  if not uri:match("%.lt$") then return nil end
  local chunk = chunk_of(text, uri:match("[^/]*$"))
  if not chunk then return (text:gsub("[^\n]", "")) end
  -- Pieces between two pieces of code make one edit: an empty edit next
  -- to the code (the spaces after `<%=`) would draw positions to it.
  local diffs, last = {}, nil
  for _, piece in ipairs(chunk.pieces) do
    if piece.code then
      last = nil
    elseif last then
      last.finish, last.text = piece.finish, last.text .. piece.text
    else
      last = { start = piece.start, finish = piece.finish, text = piece.text }
      diffs[#diffs + 1] = last
    end
  end
  -- An edit shorter than what it replaces is padded with spaces to its
  -- length: LuaLS maps a position at its end one byte early, onto the
  -- space before the code (`" %><%= "` -> `"); _e("`).
  for _, diff in ipairs(diffs) do
    local length = diff.finish - diff.start + 1
    if #diff.text < length then diff.text = diff.text .. (" "):rep(length - #diff.text) end
  end
  -- The locals of the first line (template functions, helpers, inputs)
  -- used once at the end, for LuaLS only: an unused one would be reported
  -- inside the line it never shows.
  local names = {}
  if #chunk.decl.params > 0 then names = { "include", "layout", "escape", "raw" } end
  for _, helper in ipairs(chunk.decl.helpers) do names[#names + 1] = helper.name end
  for _, param in ipairs(chunk.decl.params) do names[#names + 1] = param.name end
  if #names > 0 then
    diffs[#diffs + 1] = { start = #text + 1, finish = #text, text = " local _ = { " .. table.concat(names, ", ") .. " }" }
  end
  return diffs
end

-- LuaLS changes its settings for some actions (mark a global, disable a
-- lint in the workspace, a library's settings) by writing them into the
-- project's .luarc.json, the settings file luna gave it, or the editor's
-- settings. luna writes nothing into a project and its settings come
-- from Luna.toml: such changes hold in memory, for the session.
-- (Only inside LuaLS: a script that loads the plugin alone has no `log`.)
---@diagnostic disable-next-line: undefined-global
if log then
  local client = require("client")
  local set_config = client.setConfig
  ---@diagnostic disable-next-line: duplicate-set-field, redundant-parameter
  function client.setConfig(changes) return set_config(changes, true) end

  -- What luna corrects in LuaLS's own behaviour (a change that is never diagnosed): fixes.lua. A fix that cannot
  -- load never takes the plugin with it.
  local loaded, fixes = pcall(dofile, here .. "/fixes.lua")
  if loaded then
    fixes.apply()
  else
    log.warn("luna: fixes.lua: " .. tostring(fixes))
  end
end

-- luna's own lints (internals/specs/luna-lint.md): each a module of
-- diagnostics/ next to this file, with a default severity and file status
-- and a name `---@diagnostic` comments know. Their level is luna's:
-- luna lint keeps or drops what they report.
local diagnostic = require("proto.diagnostic")
local define = require("proto.define")

-- Each a module of diagnostics/ (codes in src/cmd/diagnostics/codes/: the
-- xx50+ of each range); luna.lint is what they share.
local LINTS = {
  "missing-std-module", "thread-upvalue", "embed-unresolved", "format-arguments", "int64-number-compare",
  "unchecked-result", "non-literal-require", "pcall-of-call", "self-assignment", "format-extra-arguments",
  "std-alias", "redundant-nil", "flippable-negation", "bool-comparison",
  "concat-in-loop", "table-insert-append",
  "missing-doc", "missing-param-type", "missing-return-doc", "bare-url", "unknown-doc-section", "missing-example",
}

package.preload["luna.lint"] = function() return dofile(here .. "/lint.lua") end
for _, name in ipairs(LINTS) do
  package.preload["core.diagnostics." .. name] = function()
    return dofile(here .. "/diagnostics/" .. name .. ".lua")
  end
  define.DiagnosticDefaultSeverity[name] = "Warning"
  define.DiagnosticDefaultNeededFileStatus[name] = "Any"
  diagnostic.getDiagAndErrNameMap()[name] = true
end
-- Not proto.diagnostic.register: LuaLS's --check sets every registered
-- diagnostic's status in neededFileStatus, and that table is checked
-- against the names LuaLS knew before this plugin, so one of ours would
-- drop the whole table (codestyle-check, among others, would then never
-- run). The default tables above are all a diagnostic needs.

-- luna lsp and @std.template's files (`.lt`, internals/specs/luna-lsp.md): what
-- luna knows of a template that LuaLS does not, from the same translator
-- LuaLS's plugin uses: where its code is (requests, diagnostics and edits
-- outside it are dropped), whether it declares its inputs, and the error
-- of one that does not translate (E0114 template-error).
local translate = require("@std.template.internal.translate")
local codes = require("luna.cmd.diagnostics.codes")

local templates = {}

---Whether `uri` is a template.
---@param uri any
---@return boolean
function templates.is(uri)
  return type(uri) == "string" and uri:match("%.lt$") ~= nil
end

---What luna knows of a template's `text`: `{spans, declared}` (the byte
---spans of its tags' Lua, whether it declares inputs), or `{error}`, a
---diagnostic for the editor (it does not translate, or its chunk does
---not compile).
---@param text string
---@param name string
---@return {spans?: {[1]: integer, [2]: integer}[], declared?: boolean, error?: table}
function templates.read(text, name)
  local chunk, err = translate.chunk(text, name)
  local function failure(message)
    local line = tonumber(tostring(message):match(":(%d+): ")) or 1
    return {
      range = { start = { line = line - 1, character = 0 }, ["end"] = { line = line - 1, character = 0 } },
      severity = 1,
      code = codes.get("template-error").code,
      source = "luna",
      message = (tostring(message):gsub("^.-:%d+: ", "")),
    }
  end
  if not chunk then return { error = failure(err) } end
  -- The tags' bodies, an empty one too: where a user starts typing.
  local info = { spans = chunk.tags, declared = #chunk.decl.params > 0 }
  -- A chunk that does not compile (`<%= (1 %>`): LuaLS's own error would
  -- sit on generated text, so luna says it, on its line; the rest of
  -- what LuaLS knows stays (a template is often half typed).
  local ok, compile_err = loadstring(chunk.code, "=" .. name)
  if not ok then info.error, info.compiled = failure(compile_err), false end
  return info
end

---Whether the byte offset `at` (1-based: the position before that byte)
---is inside code of `info` (templates.read's), its end included.
---@param info table
---@param at integer
---@return boolean
function templates.in_code(info, at)
  for _, span in ipairs(info.spans or {}) do
    if at >= span[1] and at <= span[2] + 1 then return true end
  end
  return false
end

return templates

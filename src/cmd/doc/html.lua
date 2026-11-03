-- luna doc's HTML of doc comments (internals/specs/luna-doc.md): Markdown parsed
-- by @std.markdown (md4c), written by luna. `` [`name`] `` and
-- `[text](name)` links are resolved by the caller; Lua blocks are
-- highlighted with luna's tokenizer (luna.cmd.lib.highlight), at build
-- time; raw HTML is always text, and links to `javascript:` and the like
-- are dropped.
local markdown = require("@std.markdown")
local highlight = require("luna.cmd.lib.highlight")

local html = {}

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }

---`s` with `&`, `<`, `>`, `"` and `'` escaped.
---@param s string
---@return string
function html.escape(s)
  return (tostring(s):gsub("[&<>\"']", ESCAPES))
end

local escape = html.escape

-- What a type looks like in an annotation (no spaces: `string?`,
-- `"en"|"es"`, `table<string, integer>` up to its first space).
local TYPED = {
  param = "name type",
  field = "name type",
  ["return"] = "type",
  type = "type",
  class = "type",
  alias = "type",
  cast = "name type",
  generic = "type",
  overload = "type",
  enum = "type",
}

-- A comment as highlighted HTML: a `---@tag` line shows its tag, and the
-- name and type that follow it, apart from the rest of the comment.
local function comment_html(text)
  local dashes, tag, rest = text:match("^(%-%-%-%s*)@([%w_]+)(.*)$")
  local shape = tag and TYPED[tag]
  if not tag then return '<span class="tk-comment">' .. escape(text) .. "</span>" end
  local out = { '<span class="tk-comment">' .. escape(dashes) .. "</span>",
    '<span class="tk-doctag">@' .. escape(tag) .. "</span>" }
  if shape then
    for part in shape:gmatch("%S+") do
      local space, word, after = rest:match("^(%s+)(%S+)(.*)$")
      if not word then break end
      out[#out + 1] = escape(space) .. '<span class="tk-' .. (part == "name" and "docname" or "type") .. '">'
        .. escape(word) .. "</span>"
      rest = after
    end
  end
  if rest ~= "" then out[#out + 1] = '<span class="tk-comment">' .. escape(rest) .. "</span>" end
  return table.concat(out)
end

-- A token as HTML.
local function token_html(kind, text)
  if kind == "normal" then return escape(text) end
  if kind == "comment" then return comment_html(text) end
  return '<span class="tk-' .. kind .. '">' .. escape(text) .. "</span>"
end

---Lua code as highlighted HTML: spans `tk-<kind>` (luna's tokenizer's
---kinds: keyword, string, comment, number…).
---@param code string
---@return string
function html.lua(code)
  local out = {}
  for _, token in ipairs(highlight.tokens(code)) do out[#out + 1] = token_html(token[1], token[2]) end
  return table.concat(out)
end

---A signature (`function m.f(x: string) -> name: integer`) as highlighted
---HTML: Lua's tokens, and its parameters' and returns' types as `tk-type`.
---@param label string
---@return string
function html.signature(label)
  -- Lua's tokens, with plain text cut into words and the rest.
  local tokens = {}
  for _, token in ipairs(highlight.tokens(label)) do
    if token[1] == "normal" or token[1] == "symbol" then
      for word, rest in token[2]:gmatch("([%w_%.]*)([^%w_%.]*)") do
        if word ~= "" then tokens[#tokens + 1] = { "word", word } end
        if rest ~= "" then tokens[#tokens + 1] = { "normal", rest } end
      end
    else
      tokens[#tokens + 1] = { token[1], token[2] }
    end
  end
  -- A name is a type after `:` (to the next `,`, `(`, `)` or line) and
  -- after `->`, unless a `:` follows it (a named return).
  local in_type, pending = false, nil
  for i, token in ipairs(tokens) do
    local kind, text = token[1], token[2]
    if kind == "normal" or kind == "operator" then
      if text:find("[,()\n]") then in_type, pending = false, nil end
      if text:find(":", 1, true) then
        if pending then pending[1] = "normal" end
        in_type, pending = true, nil
      end
      if text:find("->", 1, true) or (text:find("^>") and (tokens[i - 1] or {})[2] == "-") then
        in_type, pending = true, nil
      end
    elseif kind == "word" then
      if in_type then
        token[1] = "type"
        pending = token
      else
        token[1] = "normal"
      end
    end
  end
  local out = {}
  for _, token in ipairs(tokens) do
    local text = escape(token[2])
    out[#out + 1] = token[1] == "normal" and text or ('<span class="tk-' .. token[1] .. '">' .. text .. "</span>")
  end
  return table.concat(out)
end

---Lua code as highlighted HTML, one string per line (a token over
---several lines, a long string or comment, is closed and reopened at
---each line break).
---@param code string
---@return string[]
function html.lua_lines(code)
  local lines, current = {}, {}
  for _, token in ipairs(highlight.tokens(code)) do
    local kind, text = token[1], token[2]
    local start = 1
    while true do
      local nl = text:find("\n", start, true)
      local piece = text:sub(start, nl and nl - 1 or #text)
      if piece ~= "" then current[#current + 1] = token_html(kind, piece) end
      if not nl then break end
      lines[#lines + 1] = table.concat(current)
      current = {}
      start = nl + 1
    end
  end
  lines[#lines + 1] = table.concat(current)
  return lines
end

---Whether a link's destination is safe to write: a path, an anchor, or
---an http, https, mailto or file URL. Browsers drop spaces and control
---characters from a URL (`java\tscript:` is `javascript:`), so the
---scheme is read without them.
---@param href string
---@return boolean
function html.safe_href(href)
  local bare = href:gsub("[%z\1-\32\127]", "")
  local scheme = bare:match("^([%a][%w+.-]*):")
  if not scheme and bare:match("^[^/?#]*:") then return false end
  return not scheme or ({ http = true, https = true, mailto = true, file = true })[scheme:lower()] == true
end

local safe_href = html.safe_href

---A name as HTML that breaks only after `.`, `:`, `_` or `/`
---(`std.archive.extract_options` never as `extract_option|s`).
---@param text string
---@return string
function html.breakable(text)
  return (escape(text):gsub("([%.:_/])", "%1<wbr>"))
end

---A heading's anchor: its text in lower case, words joined with `-`.
---@param text string
---@return string
function html.slug(text)
  return (text:lower():gsub("[^%w%s_-]", ""):gsub("%s+", "-"))
end

local slug = html.slug

local function plain(node, out)
  if node.text then out[#out + 1] = node.text end
  for _, child in ipairs(node) do plain(child, out) end
  return out
end

-- The children of an inline container, with `[` code `]` turned into an
-- intra-doc link (md4c leaves a bracket with no destination as text).
local function inlines(node, ctx, out)
  local i = 1
  while i <= #node do
    local child = node[i]
    local nxt, after = node[i + 1], node[i + 2]
    if child.type == "text" and child.text:sub(-1) == "[" and nxt and nxt.type == "code" and after
      and after.type == "text" and after.text:sub(1, 1) == "]" and after.text:sub(2, 2) ~= "(" then
      out[#out + 1] = escape(child.text:sub(1, -2))
      local href = ctx.resolve and ctx.resolve(nxt.text)
      local code = "<code>" .. escape(nxt.text) .. "</code>"
      out[#out + 1] = href and safe_href(href) and ('<a href="' .. escape(href) .. '">' .. code .. "</a>") or code
      -- The rest of the text after `]` goes on as text.
      node[i + 2] = { type = "text", text = after.text:sub(2) }
      i = i + 2
    else
      html.node(child, ctx, out)
      i = i + 1
    end
  end
end

local BLOCK_TAGS = {
  paragraph = "p",
  blockquote = "blockquote",
  table_head = "thead",
  table_body = "tbody",
  table_row = "tr",
}
local INLINE_TAGS = { emphasis = "em", strong = "strong", strikethrough = "del" }

---Writes one node to `out` (a list of strings).
---@param node table
---@param ctx table
---@param out string[]
function html.node(node, ctx, out)
  local t = node.type
  if t == "document" then
    for _, child in ipairs(node) do html.node(child, ctx, out) end
  elseif t == "paragraph" then
    if ctx.tight then
      inlines(node, ctx, out)
    else
      out[#out + 1] = "<p>"
      inlines(node, ctx, out)
      out[#out + 1] = "</p>\n"
    end
  elseif t == "heading" then
    local level = math.min(node.level + (ctx.heading or 0), 6)
    out[#out + 1] = ("<h%d id=\"%s\">"):format(level,
      escape((ctx.id_prefix or "") .. slug(table.concat(plain(node, {})))))
    inlines(node, ctx, out)
    out[#out + 1] = ("</h%d>\n"):format(level)
  elseif t == "list" then
    local tag = node.ordered and "ol" or "ul"
    out[#out + 1] = "<" ..
      tag .. ((node.ordered and node.start and node.start ~= 1) and (' start="' .. node.start .. '"') or "")
      .. ">\n"
    local tight = ctx.tight
    ctx.tight = node.tight
    for _, child in ipairs(node) do html.node(child, ctx, out) end
    ctx.tight = tight
    out[#out + 1] = "</" .. tag .. ">\n"
  elseif t == "item" then
    out[#out + 1] = "<li>"
    if node.task then out[#out + 1] = '<input type="checkbox" disabled' .. (node.checked and " checked" or "") .. "> " end
    for _, child in ipairs(node) do html.node(child, ctx, out) end
    out[#out + 1] = "</li>\n"
  elseif t == "code_block" then
    local lang = (node.lang or ""):match("^[%w_+-]*")
    -- (Hidden `# ` lines are a Lua block's only: a shell comment stays.)
    local body = lang == "lua" and html.lua(require("luna.cmd.doc.doctest").hide_lines(node.text))
      or lang == "" and html.lua(node.text)
      or escape(node.text)
    local class = "code" .. (lang ~= "" and " " .. escape(lang) or " lua")
    out[#out + 1] = '<pre class="' .. class .. '"><code>' .. body .. "</code></pre>\n"
  elseif t == "html_block" or t == "html" then
    out[#out + 1] = escape(node.text)
  elseif t == "thematic_break" then
    out[#out + 1] = "<hr>\n"
  elseif t == "table" then
    out[#out + 1] = "<table>\n"
    for _, child in ipairs(node) do html.node(child, ctx, out) end
    out[#out + 1] = "</table>\n"
  elseif BLOCK_TAGS[t] then
    out[#out + 1] = "<" .. BLOCK_TAGS[t] .. ">\n"
    for _, child in ipairs(node) do html.node(child, ctx, out) end
    out[#out + 1] = "</" .. BLOCK_TAGS[t] .. ">\n"
  elseif t == "table_cell" then
    local tag = node.header and "th" or "td"
    local align = node.align and node.align ~= "default" and (' style="text-align:' .. node.align .. '"') or ""
    out[#out + 1] = "<" .. tag .. align .. ">"
    inlines(node, ctx, out)
    out[#out + 1] = "</" .. tag .. ">\n"
  elseif t == "text" then
    out[#out + 1] = escape(node.text)
  elseif t == "softbreak" then
    out[#out + 1] = "\n"
  elseif t == "hardbreak" then
    out[#out + 1] = "<br>\n"
  elseif INLINE_TAGS[t] then
    out[#out + 1] = "<" .. INLINE_TAGS[t] .. ">"
    inlines(node, ctx, out)
    out[#out + 1] = "</" .. INLINE_TAGS[t] .. ">"
  elseif t == "code" then
    out[#out + 1] = "<code>" .. escape(node.text) .. "</code>"
  elseif t == "link" then
    local href = node.href or ""
    -- A path to another Markdown file of the docs is its page.
    if ctx.link and not href:match("^%a[%w+.-]*:") then href = ctx.link(href) or href end
    -- A destination that is no URL nor path is a name of the docs.
    if not href:match("^%a[%w+.-]*:") and not href:match("^[#./]") and ctx.resolve then
      href = ctx.resolve(href) or href
    end
    if safe_href(href) then
      out[#out + 1] = '<a href="' ..
        escape(href) .. '"' .. (node.title and (' title="' .. escape(node.title) .. '"') or "") .. ">"
      inlines(node, ctx, out)
      out[#out + 1] = "</a>"
    else
      inlines(node, ctx, out)
    end
  elseif t == "image" then
    if safe_href(node.src or "") then
      out[#out + 1] = '<img src="' ..
        escape(node.src or "") .. '" alt="' .. escape(table.concat(plain(node, {}))) .. '">'
    end
  else
    for _, child in ipairs(node) do html.node(child, ctx, out) end
  end
end

---@class luna.doc.html_options
---@field resolve? fun(name: string): string? the link of a name of the docs (nil: it stays code)
---@field link? fun(href: string): string? the page of a link's destination (nil: it stays as written)
---@field heading? integer levels to shift headings by
---@field id_prefix? string put before every heading's id (an item's path: two items' `# Errors` differ)

---Markdown as HTML (see luna.doc.html_options).
---@param source string
---@param opts? luna.doc.html_options
---@return string
function html.render(source, opts)
  local out = {}
  html.node(markdown.parse(source or ""), opts or {}, out)
  return table.concat(out)
end

---Markdown of one line (a summary) as inline HTML, no paragraph.
---@param source string
---@param opts? luna.doc.html_options
---@return string
function html.inline(source, opts)
  local ctx = { resolve = opts and opts.resolve, tight = true }
  local out = {}
  html.node(markdown.parse(source or ""), ctx, out)
  return (table.concat(out):gsub("\n$", ""))
end

return html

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

-- Shell (sh, bash, zsh): a small highlighter of its own, the same token
-- classes as Lua's. Commands, keywords and flags are told by their place;
-- inside double quotes only a variable is highlighted.
local SHELL_KEYWORDS = {
  ["if"] = true,
  ["then"] = true,
  ["else"] = true,
  ["elif"] = true,
  ["fi"] = true,
  ["for"] = true,
  ["do"] = true,
  ["done"] = true,
  ["while"] = true,
  ["until"] = true,
  ["case"] = true,
  ["esac"] = true,
  ["function"] = true,
  ["in"] = true,
  ["export"] = true,
  ["local"] = true,
  ["return"] = true,
}
-- The keywords after which a command comes.
local SHELL_STARTS = {
  ["if"] = true,
  ["then"] = true,
  ["else"] = true,
  ["elif"] = true,
  ["do"] = true,
  ["while"] = true,
  ["until"] = true,
}
-- The operators after which a command comes.
local SHELL_CHAINS = { ["|"] = true, ["||"] = true, ["&&"] = true, [";"] = true, ["&"] = true }

-- `$name`, `$1`, `${...}` at `i` of `s`: the index of its last character.
local function shell_variable_end(s, i)
  if s:sub(i, i) ~= "$" then return nil end
  if s:sub(i + 1, i + 1) == "{" then
    local close = s:find("}", i + 2, true)
    return close
  end
  local name = s:match("^[%a_][%w_]*", i + 1) or s:match("^%d", i + 1)
  return name and i + #name or nil
end

---Shell code as highlighted HTML (the tokens `tk-keyword`, `tk-string`,
---`tk-comment`, `tk-function` for a command, `tk-literal` for a flag,
---`tk-operator`, `tk-variable`). Everything is escaped.
---@param code string
---@param command? boolean the code starts where a command does (default true)
---@return string
function html.shell(code, command)
  local out, n, i = {}, #code, 1
  if command == nil then command = true end
  local function put(class, text)
    if text == "" then return end
    local s = escape(text)
    out[#out + 1] = class and ('<span class="tk-' .. class .. '">' .. s .. "</span>") or s
  end
  -- A double-quoted string from `i`: its variables are highlighted, the rest is string.
  local function double(i)
    local start, j = i, i + 1
    while j <= n do
      local ch = code:sub(j, j)
      local var = ch == "$" and shell_variable_end(code, j)
      if ch == "\\" then
        j = j + 2
      elseif ch == '"' then
        put("string", code:sub(start, j))
        return j + 1
      elseif var then
        put("string", code:sub(start, j - 1))
        put("variable", code:sub(j, var))
        start, j = var + 1, var + 1
      else
        j = j + 1
      end
    end
    put("string", code:sub(start, n))
    return n + 1
  end
  while i <= n do
    local c = code:sub(i, i)
    local var = c == "$" and shell_variable_end(code, i)
    if c:match("%s") then
      put(nil, c)
      -- A line ends a command, unless a backslash continues it.
      if c == "\n" and not code:sub(1, i - 1):find("\\[ \t]*$") then command = true end
      i = i + 1
    elseif c == "#" and (i == 1 or code:sub(i - 1, i - 1):match("[%s;|&(]")) then
      local nl = code:find("\n", i, true)
      put("comment", code:sub(i, (nl or n + 1) - 1))
      i = nl or n + 1
    elseif c == "'" then
      local close = code:find("'", i + 1, true) or n
      put("string", code:sub(i, close))
      command, i = false, close + 1
    elseif c == '"' then
      command, i = false, double(i)
    elseif var then
      put("variable", code:sub(i, var))
      command, i = false, var + 1
    elseif c == "(" or c == ")" then
      put(nil, c)
      command, i = c == "(", i + 1
    elseif code:match("^[|&;<>]", i) then
      local op = code:match("^||", i) or code:match("^&&", i) or code:match("^>>", i) or code:match("^>&", i)
        or c
      put("operator", op)
      command, i = SHELL_CHAINS[op] == true, i + #op
    else
      -- A word: up to a space, a quote, a `$` or an operator.
      local stop = code:find("[%s'\"%$|&;<>()]", i + 1) or n + 1
      local word = code:sub(i, stop - 1)
      i = stop
      if word:match("^[%a_][%w_]*=") then
        put(nil, word)
      elseif command and SHELL_KEYWORDS[word] then
        put("keyword", word)
        command = SHELL_STARTS[word] == true
      elseif command then
        put("function", word)
        command = false
      elseif word:match("^%-%-?%w") then
        put("literal", word)
        command = false
      else
        put(nil, word)
        command = false
      end
    end
  end
  return table.concat(out)
end

---A console session as highlighted HTML: a line that starts with `$ ` is
---a prompt and a command (`tk-prompt`, then `html.shell`), any other line
---is output and stays plain.
---@param code string
---@return string
function html.console(code)
  local lines = {}
  local pos = 1
  while true do
    local nl = code:find("\n", pos, true)
    local line = code:sub(pos, (nl or #code + 1) - 1)
    local command = line:match("^%$ (.*)$")
    if command then
      lines[#lines + 1] = '<span class="tk-prompt">$ </span>' .. html.shell(command, true)
    else
      lines[#lines + 1] = escape(line)
    end
    if not nl then break end
    pos = nl + 1
  end
  return table.concat(lines, "\n")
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

---A name as HTML that breaks only after `.`, `:` or `/`, never inside a
---word (`std.archive.extract_options` never as `extract_` and `options`).
---@param text string
---@return string
function html.breakable(text)
  return (escape(text):gsub("([%.:/])", "%1<wbr>"))
end

---A heading's anchor: its text in lower case, words joined with `-`;
---letters outside ASCII are kept (`Introducción` -> `introducción`), as
---GitHub keeps them.
---@param text string
---@return string
function html.slug(text)
  return (text:lower():gsub("[^%w%s_%-\128-\255]", ""):gsub("%s+", "-"))
end

local slug = html.slug

-- The ids a page's contents has taken, by its table (see `toc`).
local toc_ids = setmetatable({}, { __mode = "k" })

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

---TOML as highlighted HTML (Luna.toml and the like): tables' names,
---keys, strings (basic, literal, multi-line), numbers and dates,
---booleans and comments; everything escaped.
---@param code string
---@return string
function html.toml(code)
  local out, n, i, line_start = {}, #code, 1, true
  local function put(class, text)
    if text == "" then return end
    local e = escape(text)
    out[#out + 1] = class and ('<span class="tk-' .. class .. '">' .. e .. "</span>") or e
  end
  -- The end of a string that opens at `i` with `q` (one quote or three).
  local function string_end(q)
    local j = i + #q
    while j <= n do
      local ch = code:sub(j, j)
      if q:sub(1, 1) == '"' and ch == "\\" then
        j = j + 2
      elseif code:sub(j, j + #q - 1) == q then
        return j + #q - 1
      elseif #q == 1 and ch == "\n" then
        return j - 1
      else
        j = j + 1
      end
    end
    return n
  end
  while i <= n do
    local c = code:sub(i, i)
    if c == "\n" then
      put(nil, c)
      i, line_start = i + 1, true
    elseif c:match("%s") then
      put(nil, c)
      i = i + 1
    elseif c == "#" then
      local e = code:find("\n", i, true) or n + 1
      put("comment", code:sub(i, e - 1))
      i = e
    elseif c == "[" and line_start then
      -- `[table]` or `[[array of tables]]`: its name is a type.
      local open = code:match("^%[%[?", i)
      local name, close = code:match("^([^%]\n]*)(%]%]?)", i + #open)
      if name and close then
        put("operator", open)
        put("type", name)
        put("operator", close)
        i = i + #open + #name + #close
      else
        put("operator", c)
        i = i + 1
      end
      line_start = false
    elseif c == '"' or c == "'" then
      local q = code:sub(i, i + 2) == c:rep(3) and c:rep(3) or c
      local e = string_end(q)
      -- A quoted key is followed by `=` or a dot.
      local key = #q == 1 and code:match("^%s*[=.]", e + 1)
      put(key and "function" or "string", code:sub(i, e))
      i, line_start = e + 1, false
    elseif c:match("[%w_+-]") then
      local word = code:match("^[%w_+.:-]+", i)
      local key = code:match("^[%w_-]+", i)
      if key and code:match("^%s*[=.]", i + #key) and not word:match("^%d%d%d%d%-%d") then
        put("function", key)
        i = i + #key
      elseif word == "true" or word == "false" then
        put("literal", word)
        i = i + #word
      elseif word:match("^[+-]?%d") or word:match("^[+-]?inf$") or word:match("^[+-]?nan$") then
        -- Numbers, and dates and times (`1979-05-27 07:32:00Z`).
        local time = code:match("^ %d%d:[%d:.]+[%w:+-]*", i + #word)
        put("number", word .. (word:match("^%d%d%d%d%-%d%d%-%d%d$") and time or ""))
        i = i + #word + (word:match("^%d%d%d%d%-%d%d%-%d%d$") and time and #time or 0)
      else
        put(nil, word)
        i = i + #word
      end
      line_start = false
    else
      put(c:match("[=,%[%]{}.]") and "operator" or nil, c)
      i, line_start = i + 1, false
    end
  end
  return table.concat(out)
end

-- The languages highlighted as shell.
local SHELL = { sh = true, bash = true, shell = true, zsh = true }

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
    local text = table.concat(plain(node, {}))
    local id = (ctx.id_prefix or "") .. (slug(text) ~= "" and slug(text) or "section")
    if ctx.toc then
      -- A page's contents: its ids are unique (`intro`, `intro-2`), and
      -- its h2 and h3 headings are listed.
      local taken = toc_ids[ctx.toc] or {}
      toc_ids[ctx.toc] = taken
      local base, n = id, 1
      while taken[id] do
        n = n + 1; id = base .. "-" .. n
      end
      taken[id] = true
      if node.level == 2 or node.level == 3 then ctx.toc[#ctx.toc + 1] = { href = "#" .. id, text = text } end
    end
    out[#out + 1] = ("<h%d id=\"%s\">"):format(level, escape(id))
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
      or SHELL[lang] and html.shell(node.text, true)
      or lang == "console" and html.console(node.text)
      or lang == "toml" and html.toml(node.text)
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
---@field toc? {href: string, text: string}[] filled with the page's h2 and h3 headings (their ids are made unique)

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

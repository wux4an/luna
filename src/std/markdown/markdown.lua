-- @std.markdown: Markdown (CommonMark 0.31 and GitHub's extensions) to a
-- syntax tree and to HTML, and front matter (docs/specs/std-markdown.md).
-- md4c parses into the tree (the native core src/std/markdown/native.c,
-- @std.markdown.native); the HTML renderer is this file, so a changed
-- tree renders exactly as a parsed one.
local core = require("@std.markdown.native")
local text = require("@std.text")
local toml = require("@std.toml")
local yaml = require("@std.yaml")

---@class std.markdown
local markdown = {}

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

local function options(opts, n, func)
    if opts == nil then return {} end
    if type(opts) ~= "table" then
        error(("bad argument #%d to '%s' (table expected, got %s)"):format(n, func, type(opts)), 3)
    end
    return opts
end

--- A node of the syntax tree: `type` and, for containers, children in the
--- array part. Types: document, paragraph, heading (`level`), blockquote,
--- list (`ordered`, `tight`, `start`, `bullet`, `delimiter`), item
--- (`task`, `checked`), code_block (`text`, `info`, `lang`, `fenced`),
--- html_block (`text`), thematic_break, table (`columns`), table_head,
--- table_body, table_row, table_cell (`header`, `align`), text (`text`),
--- softbreak, hardbreak, html (`text`), emphasis, strong, strikethrough,
--- code (`text`), link (`href`, `title`, `autolink`), image (`src`, `title`).
---@class std.markdown.node
---@field type string
---@field [integer] std.markdown.node

--- The syntax tree of a Markdown text. Parsing never fails: Markdown has
--- no syntax errors.
---
--- ```lua
--- local tree = markdown.parse("Some *text*")
--- print(tree[1][2].type)   --> emphasis
--- ```
---@param source string
---@param opts? std.markdown.options
---@return std.markdown.node
function markdown.parse(source, opts)
    check_string(source, 1, "parse")
    opts = options(opts, 2, "parse")
    local flags = 0
    if opts.gfm ~= false then flags = flags + core.GFM end
    if not opts.html then flags = flags + core.NOHTML end
    if opts.hard_breaks then flags = flags + core.HARD_BREAKS end
    return core.parse(source, flags)
end

-- --- rendering --------------------------------------------------------------

local HTML_ESCAPE = {["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#x27;"}

local function escape(s)
    return (s:gsub("[&<>\"']", HTML_ESCAPE))
end

-- md4c's URL escaping: these characters stay, `&` is an entity, any other
-- byte is %XX.
local function escape_url(s)
    return (s:gsub("[^%w~%-_%.%+!%*%(%),%%#@%?=;:/%$]", function(c)
        if c == "&" then return "&amp;" end
        return ("%%%02X"):format(c:byte())
    end))
end

-- Destinations that run code or read files are dropped from links when
-- raw HTML is off (untrusted text); images may use data: for pictures.
local function safe_url(url, image)
    local scheme = url:gsub("[%c%s]", ""):match("^(%a[%w%+%.%-]*):")
    if not scheme then return url end
    scheme = scheme:lower()
    if scheme == "javascript" or scheme == "vbscript" or scheme == "file" then return "" end
    if scheme == "data" then
        local kind = url:gsub("[%c%s]", ""):lower():match("^data:image/(%w+)")
        if image and (kind == "png" or kind == "gif" or kind == "jpeg" or kind == "webp") then return url end
        return ""
    end
    return url
end

-- The text of a node's descendants (an image's alt text).
local function plain_text(node, out)
    local stack = {{node, 1}}
    while #stack > 0 do
        local top = stack[#stack]
        local child = top[1][top[2]]
        if child == nil then
            stack[#stack] = nil
        else
            top[2] = top[2] + 1
            local t = child.type
            if t == "text" or t == "code" or t == "html" then
                out[#out + 1] = child.text
            elseif t == "softbreak" or t == "hardbreak" then
                out[#out + 1] = " "
            else
                stack[#stack + 1] = {child, 1}
            end
        end
    end
    return out
end

local function heading_text(node)
    return table.concat(plain_text(node, {}))
end

--- Renders a syntax tree (from `parse`, changed or built by hand) as HTML,
--- the way md4c's own renderer writes it. Options: `html` (write raw
--- HTML; when false it is escaped and `javascript:`, `vbscript:`,
--- `file:` and `data:` link destinations are dropped), `heading_ids`
--- (`id` attributes from the headings' text, unique in the document).
---
--- ```lua
--- local tree = markdown.parse(text)
--- table.insert(tree, 1, {type = "heading", level = 1, {type = "text", text = "Notes"}})
--- print(markdown.render(tree))
--- ```
---@param tree std.markdown.node
---@param opts? std.markdown.options
---@return string
function markdown.render(tree, opts)
    if type(tree) ~= "table" or type(tree.type) ~= "string" then
        error(("bad argument #1 to 'render' (node expected, got %s)"):format(type(tree)), 2)
    end
    opts = options(opts, 2, "render")
    local trusted = opts.html
    local out, ids = {}, {}
    local function open(node)
        local t = node.type
        if t == "document" then
        elseif t == "paragraph" then out[#out + 1] = "<p>"
        elseif t == "heading" then
            local level = node.level
            if opts.heading_ids then
                local base = text.slug(heading_text(node))
                if base == "" then base = "section" end
                local id, n = base, 0
                while ids[id] do
                    n = n + 1
                    id = base .. "-" .. n
                end
                ids[id] = true
                out[#out + 1] = ('<h%d id="%s">'):format(level, escape(id))
            else
                out[#out + 1] = ("<h%d>"):format(level)
            end
        elseif t == "blockquote" then out[#out + 1] = "<blockquote>\n"
        elseif t == "list" then
            if not node.ordered then out[#out + 1] = "<ul>\n"
            elseif (node.start or 1) == 1 then out[#out + 1] = "<ol>\n"
            else out[#out + 1] = ('<ol start="%d">\n'):format(node.start) end
        elseif t == "item" then
            if node.task then
                out[#out + 1] = '<li class="task-list-item"><input type="checkbox" class="task-list-item-checkbox" disabled'
                    .. (node.checked and " checked" or "") .. ">"
            else
                out[#out + 1] = "<li>"
            end
        elseif t == "thematic_break" then out[#out + 1] = "<hr>\n"
        elseif t == "code_block" then
            local lang = node.lang
            if lang then
                local class = lang:sub(1, 9) == "language-" and lang or "language-" .. lang
                out[#out + 1] = ('<pre><code class="%s">'):format(escape(class))
            else
                out[#out + 1] = "<pre><code>"
            end
            out[#out + 1] = escape(node.text or "")
            out[#out + 1] = "</code></pre>\n"
        elseif t == "html_block" then
            out[#out + 1] = trusted and node.text or escape(node.text or "")
        elseif t == "table" then out[#out + 1] = "<table>\n"
        elseif t == "table_head" then out[#out + 1] = "<thead>\n"
        elseif t == "table_body" then out[#out + 1] = "<tbody>\n"
        elseif t == "table_row" then out[#out + 1] = "<tr>\n"
        elseif t == "table_cell" then
            local tag = node.header and "th" or "td"
            local align = node.align
            if align and align ~= "default" then
                out[#out + 1] = ('<%s align="%s">'):format(tag, escape(align))
            else
                out[#out + 1] = "<" .. tag .. ">"
            end
        elseif t == "text" then out[#out + 1] = escape(node.text)
        elseif t == "softbreak" then out[#out + 1] = "\n"
        elseif t == "hardbreak" then out[#out + 1] = "<br>\n"
        elseif t == "html" then out[#out + 1] = trusted and node.text or escape(node.text)
        elseif t == "emphasis" then out[#out + 1] = "<em>"
        elseif t == "strong" then out[#out + 1] = "<strong>"
        elseif t == "strikethrough" then out[#out + 1] = "<del>"
        elseif t == "code" then out[#out + 1] = "<code>" .. escape(node.text or "") .. "</code>"
        elseif t == "link" then
            local href = node.href or ""
            if not trusted then href = safe_url(href, false) end
            out[#out + 1] = '<a href="' .. escape_url(href) .. '"'
            if node.title then out[#out + 1] = ' title="' .. escape(node.title) .. '"' end
            out[#out + 1] = ">"
        elseif t == "image" then
            local src = node.src or ""
            if not trusted then src = safe_url(src, true) end
            out[#out + 1] = '<img src="' .. escape_url(src) .. '" alt="' .. escape(table.concat(plain_text(node, {})))
                .. '"'
            if node.title then out[#out + 1] = ' title="' .. escape(node.title) .. '"' end
            out[#out + 1] = ">"
            return false -- the children are the alt text
        else
            error(("markdown.render: unknown node type %q"):format(tostring(t)), 3)
        end
        return true
    end
    local CLOSE = {
        paragraph = "</p>\n", blockquote = "</blockquote>\n", item = "</li>\n", table = "</table>\n",
        table_head = "</thead>\n", table_body = "</tbody>\n", table_row = "</tr>\n", emphasis = "</em>",
        strong = "</strong>", strikethrough = "</del>", link = "</a>",
    }
    local function close(node)
        local t = node.type
        if t == "heading" then out[#out + 1] = ("</h%d>\n"):format(node.level)
        elseif t == "list" then out[#out + 1] = node.ordered and "</ol>\n" or "</ul>\n"
        elseif t == "table_cell" then out[#out + 1] = node.header and "</th>\n" or "</td>\n"
        elseif CLOSE[t] then out[#out + 1] = CLOSE[t] end
    end
    local stack = {}
    if open(tree) then stack[1] = {tree, 1} end
    while #stack > 0 do
        local top = stack[#stack]
        local child = top[1][top[2]]
        if child == nil then
            stack[#stack] = nil
            close(top[1])
        else
            top[2] = top[2] + 1
            if type(child) ~= "table" then
                error("markdown.render: a child must be a node", 2)
            end
            if open(child) then stack[#stack + 1] = {child, 1} end
        end
    end
    return table.concat(out)
end

--- Markdown to HTML: `render(parse(source, opts), opts)`. Options: `gfm`
--- (tables, strikethrough, task lists, autolinks; default true), `html`
--- (raw HTML passes through; default false: it is escaped and dangerous
--- link destinations are dropped), `heading_ids`, `hard_breaks`.
---
--- ```lua
--- print(markdown.to_html("# Hi\n\n| a | b |\n|---|---|\n| 1 | 2 |\n"))
--- ```
---@param source string
---@param opts? std.markdown.options
---@return string
function markdown.to_html(source, opts)
    check_string(source, 1, "to_html")
    return markdown.render(markdown.parse(source, opts), opts)
end

--- The front matter of a text: YAML between `---` lines or TOML between
--- `+++` lines at its very start. Returns the decoded table, the body and
--- the format (`"yaml"` or `"toml"`); without front matter, `nil` and the
--- whole text; when it does not decode, `nil`, a message and `"invalid"`.
---
--- ```lua
--- local meta, body = markdown.frontmatter(post)
--- if meta then print(meta.title) end
--- ```
---@param source string
---@return table? meta
---@return string body_or_err
---@return string? format_or_code `"yaml"`/`"toml"`, or `"invalid"`
function markdown.frontmatter(source)
    check_string(source, 1, "frontmatter")
    local start = source:sub(1, 3) == "\239\187\191" and 4 or 1 -- a BOM
    local fence = source:sub(start, start + 2)
    if fence ~= "---" and fence ~= "+++" then return nil, source end
    local first = source:match("^[ \t]*\r?\n()", start + 3)
    if not first then return nil, source end
    -- The closing fence: the first line that is only the fence.
    local pos = first
    while pos <= #source do
        local line_end = source:find("\n", pos, true) or #source + 1
        local line = source:sub(pos, line_end - 1):gsub("\r$", "")
        if line:sub(1, 3) == fence and line:sub(4):match("^[ \t]*$") then
            local raw, body = source:sub(first, pos - 1), source:sub(line_end + 1)
            local format = fence == "---" and "yaml" or "toml"
            local meta, err
            if format == "yaml" then
                meta, err = yaml.decode(raw)
                if meta == yaml.null then meta = {} end
                if meta ~= nil and type(meta) ~= "table" then
                    meta, err = nil, "yaml front matter is not a mapping"
                end
            else
                meta, err = toml.decode(raw)
            end
            if meta == nil then return nil, "markdown.frontmatter: " .. tostring(err), "invalid" end
            return meta, body, format
        end
        pos = line_end + 1
    end
    return nil, source
end

---@class std.markdown.options
---@field gfm? boolean GitHub's extensions (default true)
---@field html? boolean raw HTML passes through; dangerous links are kept (default false)
---@field heading_ids? boolean `id` attributes on headings
---@field hard_breaks? boolean every line break is a `<br>`

return markdown

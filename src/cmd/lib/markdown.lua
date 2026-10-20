-- Markdown for luna's own terminal output (`luna --explain`), in the
-- spirit of charm's glow: @std.markdown's tree drawn with colors, text
-- wrapped to the terminal, Lua code highlighted (luna.cmd.lib.highlight).
-- Internal: not part of @std. Depth 0 keeps the layout without colors.
local color = require("@std.color")
local highlight = require("luna.cmd.lib.highlight")
local markdown = require("@std.markdown")
local tty = require("@std.tty")

local term = {}

-- Styles per role (named colors: the terminal's theme picks the shades,
-- so they read on dark and light backgrounds).
local STYLES = {
    h1 = {fg = "black", bg = "magenta", bold = true},
    heading = {fg = "magenta", bold = true}, mark = {fg = "magenta", dim = true},
    code = {fg = "cyan"}, emphasis = {italic = true}, strong = {bold = true},
    strikethrough = {strike = true}, link = {fg = "blue", underline = true}, url = {dim = true},
    bullet = {fg = "magenta", bold = true}, quote = {fg = "bright_black"}, rule = {fg = "bright_black"},
    gutter = {fg = "bright_black"}, lang = {fg = "bright_black", italic = true},
    keyword = {fg = "magenta", bold = true}, keyword2 = {fg = "cyan"}, literal = {fg = "yellow"},
    string = {fg = "green"}, comment = {fg = "bright_black", italic = true}, number = {fg = "yellow"},
    operator = {fg = "red"}, ["function"] = {fg = "blue"},
}

-- Control characters as visible text (`^[` for ESC, `<U+009B>` for a C1
-- control, `\xFF` for a byte that is not UTF-8; a tab is 4 spaces): a
-- document can never write an escape sequence of its own.
local function visible(s)
    local out, i, n = {}, 1, #s
    while i <= n do
        local b = s:byte(i)
        local size = b < 0x80 and 1 or (b >= 0xC2 and b <= 0xDF) and 2 or (b >= 0xE0 and b <= 0xEF) and 3
            or (b >= 0xF0 and b <= 0xF4) and 4 or nil
        local seq = size and s:sub(i, i + size - 1)
        if seq and size > 1 and not seq:match("^.[\128-\191]+$") then seq = nil end
        if not seq or #seq < (size or 1) then
            out[#out + 1] = ("\\x%02X"):format(b)
            i = i + 1
        else
            if seq == "\t" then
                seq = "    "
            elseif seq == "\127" then
                seq = "^?"
            elseif size == 1 and b < 32 and seq ~= "\n" then
                seq = "^" .. string.char(b + 64)
            elseif size == 2 and b == 0xC2 and seq:byte(2) <= 0x9F then
                seq = ("<U+%04X>"):format(seq:byte(2))
            end
            out[#out + 1] = seq
            i = i + size
        end
    end
    return table.concat(out)
end

-- Columns of visible text (bytes when @std.utf8 refuses it: never nil).
local function width_of(text)
    return tty.width(text) or #text
end

-- One style from several roles (later ones win).
local function merge(roles)
    local spec = {}
    for _, role in ipairs(roles) do
        for k, v in pairs(STYLES[role] or {}) do spec[k] = v end
    end
    return spec
end

-- Inline nodes -> pieces {text, roles}; a hard break is {break = true}.
local function inlines(node, roles, out)
    for _, child in ipairs(node) do
        if type(child) == "table" then
            local t = child.type
            if t == "text" or t == "html" then
                out[#out + 1] = {text = visible(child.text or ""), roles = roles}
            elseif t == "softbreak" then
                out[#out + 1] = {text = " ", roles = roles}
            elseif t == "hardbreak" then
                out[#out + 1] = {hard = true}
            elseif t == "code" then
                local inner = {unpack(roles)}
                inner[#inner + 1] = "code"
                out[#out + 1] = {text = visible(child.text or ""), roles = inner}
            elseif t == "image" then
                local alt = {}
                inlines(child, {}, alt)
                local text = {}
                for _, p in ipairs(alt) do text[#text + 1] = p.text or "" end
                out[#out + 1] = {text = "[image: " .. table.concat(text) .. "]", roles = {"url"}}
            else
                local inner = {unpack(roles)}
                inner[#inner + 1] = t
                inlines(child, inner, out)
                local label = {}
                for _, c in ipairs(child) do label[#label + 1] = type(c) == "table" and c.text or "" end
                if t == "link" and child.href and child.href ~= "" and table.concat(label) ~= child.href
                    and "mailto:" .. table.concat(label) ~= child.href then
                    out[#out + 1] = {text = " (" .. visible(child.href) .. ")", roles = {"url"}}
                end
            end
        end
    end
    return out
end

-- Pieces wrapped to `width` columns: painted lines. A word is what lies
-- between spaces, possibly of several pieces (`fs.write`,).
local function wrap(pieces, width, depth)
    local lines, line, used = {}, {}, 0
    local word, word_width = {}, 0
    local function flush_line()
        lines[#lines + 1] = table.concat(line)
        line, used = {}, 0
    end
    local function flush_word()
        if #word == 0 then return end
        if used > 0 and used + 1 + word_width > width then flush_line() end
        if used > 0 then
            line[#line + 1] = " "
            used = used + 1
        end
        for _, w in ipairs(word) do line[#line + 1] = w end
        used = used + word_width
        word, word_width = {}, 0
    end
    local function add(text, roles)
        if text ~= "" then
            word[#word + 1] = color.paint(text, merge(roles), depth)
            word_width = word_width + width_of(text)
        end
    end
    for _, piece in ipairs(pieces) do
        if piece.hard then
            flush_word()
            flush_line()
        elseif piece.atom then
            add(piece.text, piece.roles)
        else
            local at = 1
            while at <= #piece.text do
                local s, e = piece.text:find("%s+", at)
                if not s then
                    add(piece.text:sub(at), piece.roles)
                    break
                end
                add(piece.text:sub(at, s - 1), piece.roles)
                flush_word()
                at = e + 1
            end
        end
    end
    flush_word()
    if used > 0 then flush_line() end
    return lines
end

-- Lua code -> painted lines (a token that spans lines is painted per line,
-- so a prefix never sits inside a color).
local function code_lines(text, lang, depth)
    local lines, current = {}, {}
    local tokens = (lang == "lua" or lang == nil) and highlight.tokens(text) or {{"normal", text}}
    for _, token in ipairs(tokens) do
        local kind, first = token[1], true
        for part in (token[2] .. "\n"):gmatch("(.-)\n") do
            part = visible(part)
            if not first then
                lines[#lines + 1] = table.concat(current)
                current = {}
            end
            first = false
            if part ~= "" then current[#current + 1] = color.paint(part, STYLES[kind] or {}, depth) end
        end
    end
    lines[#lines + 1] = table.concat(current)
    return lines
end

local render_blocks

-- `lines` with `first` before the first and `rest` before the others.
local function prefixed(lines, first, rest, out)
    for i, l in ipairs(lines) do out[#out + 1] = (i == 1 and first or rest) .. l end
    return out
end

-- One block -> its painted lines.
local function render_block(node, width, depth)
    local t = node.type
    local function paint(text, role) return color.paint(text, STYLES[role], depth) end
    if t == "paragraph" then
        return wrap(inlines(node, {}, {}), width, depth)
    elseif t == "heading" then
        if node.level == 1 then
            -- A band per line, its text wrapped inside it.
            local lines = wrap(inlines(node, {}, {}), math.max(width - 2, 1), 0)
            for i, l in ipairs(lines) do lines[i] = paint(" " .. l .. " ", "h1") end
            return lines
        end
        local text = wrap(inlines(node, {"heading"}, {}), width - node.level - 1, depth)
        return prefixed(text, paint(("#"):rep(node.level), "mark") .. " ", (" "):rep(node.level + 1), {})
    elseif t == "blockquote" then
        -- Deep enough that no room is left: the text without more bars.
        if width < 12 then return render_blocks(node, width, depth) end
        local bar = paint("│", "quote") .. " "
        return prefixed(render_blocks(node, width - 2, depth), bar, bar, {})
    elseif t == "list" then
        local out, number = {}, node.start or 1
        for _, item in ipairs(node) do
            local marker = node.ordered and (number .. ". ") or "• "
            if item.task then marker = marker .. (item.checked and "[✓] " or "[ ] ") end
            number = number + 1
            local pad = (" "):rep(width_of(marker))
            -- No room left for an indent: the marker on a line of its own.
            if width - #pad < 10 then
                out[#out + 1] = paint(marker, "bullet")
                pad = ""
            end
            local first = pad == "" and "" or paint(marker, "bullet")
            prefixed(render_blocks(item, width - #pad, depth, true), first, pad, out)
        end
        return out
    elseif t == "code_block" then
        local text = (node.text or ""):gsub("\n$", "")
        local gutter = "  " .. paint("│", "gutter") .. " "
        local out = {}
        if node.lang and node.lang ~= "" then out[1] = "  " .. paint(visible(node.lang), "lang") end
        return prefixed(code_lines(text, node.lang, depth), gutter, gutter, out)
    elseif t == "thematic_break" then
        return {paint(("─"):rep(math.min(width, 40)), "rule")}
    elseif t == "table" then
        local rows, widths = {}, {}
        for _, part in ipairs(node) do
            for _, row in ipairs(part) do
                local cells = {}
                for i, cell in ipairs(row) do
                    local text = {}
                    for _, p in ipairs(inlines(cell, {}, {})) do text[#text + 1] = p.text or " " end
                    cells[i] = table.concat(text)
                    widths[i] = math.max(widths[i] or 0, width_of(cells[i]))
                end
                rows[#rows + 1] = {cells = cells, header = part.type == "table_head"}
            end
        end
        local total = 3 * (#widths - 1)
        for _, w in ipairs(widths) do total = total + w end
        if total > width then
            -- Too wide: each row as `header: value` lines, wrapped.
            local out, head = {}, rows[1] and rows[1].header and rows[1].cells or {}
            for _, row in ipairs(rows) do
                if not row.header then
                    if #out > 0 then out[#out + 1] = "" end
                    for i, text in ipairs(row.cells) do
                        local pieces = {{text = (head[i] or tostring(i)) .. ":", roles = {"strong"}},
                                        {text = " " .. text, roles = {}}}
                        for _, l in ipairs(wrap(pieces, width, depth)) do out[#out + 1] = l end
                    end
                end
            end
            return out
        end
        local out, bar = {}, paint(" │ ", "rule")
        for _, row in ipairs(rows) do
            local cells = {}
            for i, text in ipairs(row.cells) do
                local padded = i == #row.cells and text or text .. (" "):rep(widths[i] - width_of(text))
                cells[i] = row.header and paint(padded, "strong") or padded
            end
            out[#out + 1] = table.concat(cells, bar)
            if row.header then
                local rule = {}
                for i in ipairs(row.cells) do rule[i] = ("─"):rep(widths[i]) end
                out[#out + 1] = paint(table.concat(rule, "─┼─"), "rule")
            end
        end
        return out
    elseif t == "html_block" then
        local out = {}
        for l in ((node.text or ""):gsub("\n$", "") .. "\n"):gmatch("(.-)\n") do out[#out + 1] = visible(l) end
        return out
    end
    return wrap(inlines(node, {}, {}), width, depth)
end

-- A container's blocks, a blank line between them (none inside a list's
-- item that is only text).
local BLOCKS = {paragraph = true, heading = true, blockquote = true, list = true, code_block = true,
                thematic_break = true, table = true, html_block = true}

function render_blocks(node, width, depth, tight)
    -- A tight list's item holds its inlines without a paragraph: each run
    -- of them is one.
    local children, run = {}, nil
    for _, child in ipairs(node) do
        if type(child) == "table" and not BLOCKS[child.type] then
            if not run then
                run = {type = "paragraph"}
                children[#children + 1] = run
            end
            run[#run + 1] = child
        else
            run = nil
            children[#children + 1] = child
        end
    end
    local out = {}
    for _, child in ipairs(children) do
        if type(child) == "table" then
            if #out > 0 and not (tight and child.type == "list") then
                if not tight then out[#out + 1] = "" end
            end
            for _, l in ipairs(render_block(child, math.max(width, 1), depth)) do out[#out + 1] = l end
        end
    end
    return out
end

-- Nodes deeper than this are drawn as their text: the drawing recurses
-- once per level, and a document can nest thousands deep.
local MAX_DEPTH = 48

-- The text of a subtree, gathered without recursion.
local function plain_text(node)
    local parts, stack = {}, {node}
    while #stack > 0 do
        local n = table.remove(stack)
        if type(n) == "table" then
            if n.text then parts[#parts + 1] = n.text end
            for i = #n, 1, -1 do stack[#stack + 1] = n[i] end
        end
    end
    return table.concat(parts, " ")
end

-- The tree with every node below MAX_DEPTH replaced by its text (a paragraph).
local function cap(tree)
    local stack = {{tree, 0}}
    while #stack > 0 do
        local node, depth = unpack(table.remove(stack))
        for i, child in ipairs(node) do
            if type(child) == "table" then
                if depth + 1 >= MAX_DEPTH and #child > 0 then
                    node[i] = {type = "paragraph", {type = "text", text = plain_text(child)}}
                else
                    stack[#stack + 1] = {child, depth + 1}
                end
            end
        end
    end
    return tree
end

---Markdown for a terminal: `opts.width` columns (default 80, the
---margin included), `opts.depth` colors (0: none, the layout kept),
---`opts.margin` columns on the left (default 2, as glow).
---@param source string
---@param opts? {width?: integer, depth?: integer, margin?: integer}
---@return string
function term.render(source, opts)
    opts = opts or {}
    local width = math.max(opts.width or 80, 1)
    local margin = (" "):rep(math.min(opts.margin or 2, math.floor(width / 4)))
    -- @std.markdown refuses a document nested too deep: then the text as
    -- it is, made visible.
    local ok, tree = pcall(markdown.parse, source)
    if not ok then tree = {type = "document", {type = "paragraph", {type = "text", text = source}}} end
    local lines = render_blocks(cap(tree), width - #margin, opts.depth or 0)
    for i, l in ipairs(lines) do lines[i] = l == "" and l or margin .. l end
    return table.concat(lines, "\n") .. "\n"
end

return term

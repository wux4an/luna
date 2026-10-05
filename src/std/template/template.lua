-- @std.template: text and HTML templates in embedded Lua with `<% %>` tags
-- (docs/specs/std-template.md). A template compiles to a Lua chunk with
-- one line per template line, run in an environment of its data, the
-- template helpers and the safe parts of the standard library.
local core = require("@std.template.native")
local fs = require("@std.fs")
local path = require("@std.path")

---@class std.template
local template = {}

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

local ESCAPE = {["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;"}

local function escape_html(s)
    return (s:gsub("[&<>\"']", ESCAPE))
end

-- A value `raw` marked as safe: written without escaping.
local RAW = {__tostring = function(self) return self[1] end}

local function raw(s)
    if getmetatable(s) == RAW then return s end
    return setmetatable({s == nil and "" or tostring(s)}, RAW)
end

-- What every template sees after its data, the helpers and the template
-- functions.
local STDLIB = {
    ipairs = ipairs, pairs = pairs, next = next, select = select, tostring = tostring,
    tonumber = tonumber, type = type, error = error, assert = assert, pcall = pcall,
    unpack = unpack, string = string, table = table, math = math,
    os = {date = os.date, time = os.time},
}

-- The template functions every render defines (see run).
local FUNCTIONS = {include = true, layout = true, escape = true, raw = true}

-- Where Lua code of a tag ends in a line comment, the comment rewritten as
-- a long comment, so what follows on the same line is still code. Skips
-- strings and long brackets; leaves malformed code for the compiler.
local function close_comment(code)
    local i, n = 1, #code
    while i <= n do
        local c = code:sub(i, i)
        if c == "-" and code:sub(i + 1, i + 1) == "-" then
            local level = code:match("^%[(=*)%[", i + 2)
            if level then
                local close = code:find("]" .. level .. "]", i + 2, true)
                if not close then return code end
                i = close + #level + 2
            else
                local eol = code:find("\n", i + 2, true)
                if eol then
                    i = eol + 1
                else
                    local text = code:sub(i + 2)
                    local eq = ""
                    while (text .. "]"):find("]" .. eq .. "]", 1, true) do eq = eq .. "=" end
                    return code:sub(1, i - 1) .. "--[" .. eq .. "[" .. text .. "]" .. eq .. "]"
                end
            end
        elseif c == '"' or c == "'" then
            i = i + 1
            while i <= n do
                local d = code:sub(i, i)
                if d == "\\" then i = i + 1 elseif d == c or d == "\n" then break end
                i = i + 1
            end
            i = i + 1
        elseif c == "[" and code:match("^%[=*%[", i) then
            local level = code:match("^%[(=*)%[", i)
            local close = code:find("]" .. level .. "]", i + 2 + #level, true)
            if not close then return code end
            i = close + #level + 2
        else
            i = i + 1
        end
    end
    return code
end

-- Without the spaces and tabs around a tag's code (line breaks stay).
local function trim_spaces(s)
    return (s:gsub("^[ \t]+", ""):gsub("[ \t]+$", ""))
end

local function line_at(source, pos)
    local _, count = source:sub(1, pos - 1):gsub("\n", "")
    return count + 1
end

-- The inputs a template declares: `---@param name type` lines of its
-- first code block (a description goes after `#`). Returns a list of
-- {name, optional, type}, or nil and an error message.
local function declarations(body, name, line)
    local params = {}
    for text in (body .. "\n"):gmatch("(.-)\n") do
        local param, optional, kind = text:match("^%s*%-%-%-%s*@param%s+([%a_][%w_]*)(%??)%s+(.-)%s*$")
        if param then
            kind = kind:gsub("%s*#.*$", "")
            if kind == "" or kind:find("]]", 1, true) then
                return nil, ("%s:%d: bad type for input '%s'"):format(name, line, param)
            end
            params[#params + 1] = {name = param, optional = optional == "?", type = kind}
        end
        line = line + 1
    end
    return params
end

-- The first line's prefix: the output functions and the data, and the
-- declared inputs as locals (typed for LuaLS with an inline cast).
local function preamble(params)
    if not params or #params == 0 then return "local _p, _e, _r = ...;" end
    local fields, names, values = {}, {}, {}
    for i, param in ipairs(params) do
        fields[i] = param.name .. (param.optional and "?" or "") .. ": " .. param.type
        names[i], values[i] = param.name, "_d." .. param.name
    end
    return ("local _p, _e, _r, _d0 = ...; local _d = _d0 --[[@as {%s} ]]; local %s = %s;"):format(
        table.concat(fields, ", "), table.concat(names, ", "), table.concat(values, ", "))
end

-- The Lua chunk of a template: line k of the template is line k of the
-- chunk. The chunk receives the output functions `_p` (text), `_e`
-- (escaped value) and `_r` (raw value), and the data. Returns the code
-- and the declared inputs (nil when the template declares none), or nil
-- and an error message.
local function translate(source, name)
    local out = {""}
    local text = {}
    local params
    local function flush()
        local s = table.concat(text)
        text = {}
        -- %q writes a line break as `\` + line break: lines stay 1:1.
        if s ~= "" then out[#out + 1] = ("_p(%q);"):format(s) end
    end
    local pos = 1
    while true do
        local open = source:find("<%", pos, true)
        if not open then
            text[#text + 1] = source:sub(pos)
            break
        end
        text[#text + 1] = source:sub(pos, open - 1)
        local kind = source:sub(open + 2, open + 2)
        if kind == "%" then
            text[#text + 1] = "<%"
            pos = open + 3
        else
            local start = (kind == "=" or kind == "-" or kind == "#") and open + 3 or open + 2
            local close = source:find("%>", start, true)
            if not close then
                local tag = "<%" .. ((kind == "=" or kind == "-" or kind == "#") and kind or "")
                return nil, ("%s:%d: unclosed %s"):format(name, line_at(source, open), tag)
            end
            local body, trim = source:sub(start, close - 1), false
            if body:sub(-1) == "-" and #body > 0 then body, trim = body:sub(1, -2), true end
            flush()
            if kind == "#" then
                -- Nothing but its line breaks, to keep lines 1:1.
                out[#out + 1] = ("\n"):rep(select(2, body:gsub("\n", "")))
            elseif kind == "=" then
                out[#out + 1] = "_e(" .. close_comment(trim_spaces(body)) .. ");"
            elseif kind == "-" then
                out[#out + 1] = "_r(" .. close_comment(trim_spaces(body)) .. ");"
            else
                if not params then
                    local err
                    params, err = declarations(body, name, line_at(source, start))
                    if not params then return nil, err end
                end
                out[#out + 1] = close_comment(trim_spaces(body))
            end
            pos = close + 2
            if trim then
                local eol = source:match("^\r?\n", pos)
                if eol then
                    pos = pos + #eol
                    out[#out + 1] = "\n"
                end
            end
        end
    end
    flush()
    out[1] = preamble(params)
    -- Pieces are separated by a space, except at line breaks: no
    -- trailing spaces in the code (it is also what editors check).
    local code, last = {}, ""
    for _, piece in ipairs(out) do
        if piece ~= "" then
            if last ~= "" and last:sub(-1) ~= "\n" and piece:sub(1, 1) ~= "\n" then code[#code + 1] = " " end
            code[#code + 1] = piece
            last = piece
        end
    end
    return table.concat(code), params and #params > 0 and params or nil
end

-- Compiles a template of `family` (the options and the cache shared by a
-- template and the ones it includes). Returns the compiled template
-- `{name, chunk}`, or nil, message, code.
local function compile_in(family, source, name)
    local code, params = translate(source, name)
    if not code then return nil, params, "invalid" end
    local chunk, err = loadstring(code, "@" .. name)
    if not chunk then return nil, err, "invalid" end
    -- With declared inputs, every other global is a typo: found on the
    -- bytecode, before anything renders.
    if params then
        local uses = core.globals(chunk)
        for i, use in ipairs(uses) do use.index = i end
        table.sort(uses, function(a, b)
            if a.line ~= b.line then return a.line < b.line end
            return a.index < b.index
        end)
        for _, use in ipairs(uses) do
            if use.set then
                return nil, ("%s:%d: assignment to global '%s' (declare it with local)"):format(name, use.line, use.name),
                    "invalid"
            end
            if STDLIB[use.name] == nil and FUNCTIONS[use.name] == nil and family.helpers[use.name] == nil then
                return nil, ("%s:%d: unknown name '%s'"):format(name, use.line, use.name), "invalid"
            end
        end
    end
    return {name = name, chunk = chunk, family = family}
end

-- `name` as seen from the template `from`: relative names are relative to
-- its directory.
local function resolve(from, name)
    if path.is_absolute(name) then return path.normalize(name) end
    local dir = path.dirname(from)
    if dir == "." or dir == "" then return path.normalize(name) end
    return path.normalize(path.join(dir, name))
end

local run

-- The compiled template `name` (relative to `from`) of a family; raises at
-- the caller's caller (the template line that asked for it).
local function load_template(family, from, name, what)
    check_string(name, 1, what)
    local full = resolve(from, name)
    local compiled = family.cache[full]
    if not compiled then
        local source, err = family.loader(full)
        if type(source) ~= "string" then
            error(("%s '%s': %s"):format(what, name, tostring(err or "not found")), 3)
        end
        compiled, err = compile_in(family, source, full)
        if not compiled then error(err, 0) end
        family.cache[full] = compiled
    end
    return compiled
end

-- Renders a compiled template with `data`. `stack` holds the names being
-- rendered, for cycles.
function run(compiled, data, stack)
    for i = 1, #stack do
        if stack[i] == compiled.name then
            local chain = {}
            for j = i, #stack do chain[#chain + 1] = stack[j] end
            chain[#chain + 1] = compiled.name
            error("include cycle: " .. table.concat(chain, " -> "), 3)
        end
    end
    stack[#stack + 1] = compiled.name
    local family = compiled.family
    local escape = family.escape
    local buf, n = {}, 0
    local function put(s)
        n = n + 1
        buf[n] = s
    end
    local function put_escaped(v)
        if v == nil then return end
        if type(v) == "string" then
            n = n + 1
            buf[n] = escape(v)
        elseif getmetatable(v) == RAW then
            n = n + 1
            buf[n] = v[1]
        else
            n = n + 1
            buf[n] = escape(tostring(v))
        end
    end
    local function put_raw(v)
        if v == nil then return end
        n = n + 1
        buf[n] = getmetatable(v) == RAW and v[1] or tostring(v)
    end
    local layout
    local functions = {
        escape = function(s) return escape(tostring(s)) end,
        raw = raw,
        include = function(name, include_data)
            local other = load_template(family, compiled.name, name, "include")
            put(run(other, include_data or data, stack))
        end,
        layout = function(name, layout_data)
            if layout then error("layout already set: " .. layout.name, 2) end
            layout = {name = name, template = load_template(family, compiled.name, name, "layout"),
                data = layout_data or data}
        end,
    }
    local helpers = family.helpers
    local env = setmetatable({}, {__index = function(_, key)
        local v = data[key]
        if v ~= nil then return v end
        v = helpers[key]
        if v ~= nil then return v end
        v = functions[key]
        if v ~= nil then return v end
        return STDLIB[key]
    end})
    -- The chunk is shared by every render of the template: its environment
    -- is set for this render and restored after, also when it raises.
    local chunk = compiled.chunk
    local previous = getfenv(chunk)
    setfenv(chunk, env)
    local ok, err = pcall(chunk, put, put_escaped, put_raw, data)
    setfenv(chunk, previous)
    stack[#stack] = nil
    if not ok then error(err, 0) end
    local output = table.concat(buf, "", 1, n)
    if layout then
        local layout_data = setmetatable({content = raw(output)}, {__index = layout.data})
        return run(layout.template, layout_data, stack)
    end
    return output
end

local function file_loader(name)
    return fs.read(name)
end

local function family_of(opts, func)
    if opts ~= nil and type(opts) ~= "table" then
        error(("bad argument #2 to '%s' (table expected, got %s)"):format(func, type(opts)), 3)
    end
    opts = opts or {}
    for _, key in ipairs({"escape", "loader"}) do
        if opts[key] ~= nil and type(opts[key]) ~= "function" then
            error(("%s: opts.%s must be a function"):format(func, key), 3)
        end
    end
    if opts.helpers ~= nil and type(opts.helpers) ~= "table" then
        error(func .. ": opts.helpers must be a table", 3)
    end
    if opts.name ~= nil then check_string(opts.name, 2, func) end
    return {
        escape = opts.escape or escape_html,
        loader = opts.loader or file_loader,
        helpers = opts.helpers or {},
        cache = {},
    }
end

-- The render function of a compiled template.
local function renderer(compiled)
    return function(data)
        if data == nil then data = {} end
        if type(data) ~= "table" then
            error(("bad argument #1 to 'render' (table expected, got %s)"):format(type(data)), 2)
        end
        return run(compiled, data, {})
    end
end

--- Compiles a template to a function `render(data) → string`. Syntax
--- errors are `nil, message, "invalid"`, with the template's name and
--- line; errors while rendering raise, with the same position.
---
--- ```lua
--- ---@type fun(data: {name: string}): string
--- local hello = assert(template.compile("Hello, <%= name %>!"))
--- hello({name = "<b>world</b>"})   --> "Hello, &lt;b&gt;world&lt;/b&gt;!"
--- ```
---@param source string
---@param opts? std.template.options
---@return (fun(data?: table): string)? render
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function template.compile(source, opts)
    check_string(source, 1, "compile")
    local family = family_of(opts, "compile")
    local name = opts and opts.name or "template"
    local compiled, err, code = compile_in(family, source, name)
    if not compiled then return nil, err, code end
    family.cache[path.normalize(name)] = compiled
    return renderer(compiled)
end

--- Reads a template file with `@std.fs` and compiles it; its path is its
--- name, and `include`/`layout` names are relative to it.
---
--- ```lua
--- local page = assert(template.compile_file("views/page.lt"))
--- print(page({title = "Menu", items = items}))
--- ```
---@param file string
---@param opts? std.template.options
---@return (fun(data?: table): string)? render
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function template.compile_file(file, opts)
    check_string(file, 1, "compile_file")
    local family = family_of(opts, "compile_file")
    local source, err, code = family.loader(file)
    if type(source) ~= "string" then return nil, err, code end
    local name = opts and opts.name or file
    local compiled
    compiled, err, code = compile_in(family, source, name)
    if not compiled then return nil, err, code end
    family.cache[path.normalize(name)] = compiled
    return renderer(compiled)
end

-- Compiled templates of `template.render`, by options (weak) then source.
local cache = setmetatable({}, {__mode = "k"})
local NO_OPTIONS = {}

--- Compiles `source` (once per source and options) and renders it.
---
--- ```lua
--- template.render("<li><%= item %></li>", {item = "Tea"})  --> "<li>Tea</li>"
--- ```
---@param source string
---@param data? table
---@param opts? std.template.options
---@return string? output
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function template.render(source, data, opts)
    check_string(source, 1, "render")
    local by_source = cache[opts or NO_OPTIONS]
    if not by_source then
        by_source = {}
        cache[opts or NO_OPTIONS] = by_source
    end
    local fn = by_source[source]
    if not fn then
        local err, code
        fn, err, code = template.compile(source, opts)
        if not fn then return nil, err, code end
        by_source[source] = fn
    end
    return fn(data)
end

--- The Lua code a template compiles to, line for line: its declared
--- inputs are locals typed for LuaLS (`--[[@as {…} ]]`). For reading what
--- a template becomes, and for editors (`luna lsp`).
---
--- ```lua
--- print(template.to_lua("<% ---@param name string %>Hi <%= name %>"))
--- ```
---@param source string
---@param opts? std.template.options only `name` is used
---@return string? code
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function template.to_lua(source, opts)
    check_string(source, 1, "to_lua")
    family_of(opts, "to_lua")
    local code, err = translate(source, opts and opts.name or "template")
    if not code then return nil, err, "invalid" end
    return code
end

--- A value written without escaping (from `raw` in a template).
---@class std.template.raw

---@class std.template.options
---@field name? string the template's name in errors (default `"template"`)
---@field escape? fun(s: string): string replaces HTML escaping (e.g. for other output)
---@field helpers? table<string, any> extra names visible in the template
---@field loader? fun(name: string): string?, string? sources of `include` and `layout` (default: files, with `@std.fs`)

return template

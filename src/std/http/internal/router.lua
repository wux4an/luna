-- @std.http's router (docs/specs/std-http.md, "Server: applications and
-- routes"): a tree of path segments per domain. At each node a static
-- segment is tried before parameters (in the order they were added) and
-- parameters before wildcards, backtracking when a branch fails, so
-- matching is linear in the path for the usual routes. Constraints are
-- compiled when a route is added. Internal.

local url = require("@std.url")

local M = {}

local METHODS = {"CONNECT", "DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT", "TRACE"}

local function bad(path, message)
    error(("bad route %q: %s"):format(tostring(path), message), 4)
end

-- Constraints ------------------------------------------------------------------------

local function number_arg(arg, name, path)
    local n = tonumber(arg or "")
    if not n then bad(path, ("%s(n): a number expected"):format(name)) end
    return n
end

local function days_in(y, m)
    if m == 2 then return (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 29 or 28 end
    return ({31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31})[m]
end

-- A checker of a date in `format` (%Y %m %d %H %M %S; the rest literal).
local function date_checker(format, path)
    local fields, parts = {}, {"^"}
    local i = 1
    while i <= #format do
        local c = format:sub(i, i)
        if c == "%" then
            local d = format:sub(i + 1, i + 1)
            local width = ({Y = 4, m = 2, d = 2, H = 2, M = 2, S = 2})[d]
            if not width then bad(path, ("datetime: %%%s is not supported (%%Y %%m %%d %%H %%M %%S)"):format(d)) end
            fields[#fields + 1] = d
            parts[#parts + 1] = "(" .. ("%d"):rep(width) .. ")"
            i = i + 2
        else
            parts[#parts + 1] = c:match("%w") and c or "%" .. c
            i = i + 1
        end
    end
    parts[#parts + 1] = "$"
    local pattern = table.concat(parts)
    return function(value)
        local got = {value:match(pattern)}
        if #got == 0 then return false end
        local t = {}
        for k, field in ipairs(fields) do t[field] = tonumber(got[k]) end
        if t.m and (t.m < 1 or t.m > 12) then return false end
        if t.d and (t.d < 1 or t.d > days_in(t.Y or 2000, t.m or 1)) then return false end
        if (t.H and t.H > 23) or (t.M and t.M > 59) or (t.S and t.S > 60) then return false end
        return true
    end
end

local BUILTIN = {
    int = function() return function(v) return v:match("^%-?%d+$") ~= nil and #v:gsub("^%-", "") <= 15 end end,
    float = function() return function(v) return v:match("^%-?%d+%.?%d*$") ~= nil end end,
    bool = function() return function(v) return v == "true" or v == "false" end end,
    alpha = function() return function(v) return v:match("^%a+$") ~= nil end end,
    uuid = function()
        return function(v) return v:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil end
    end,
    minlen = function(arg, path) local n = number_arg(arg, "minlen", path) return function(v) return #v >= n end end,
    maxlen = function(arg, path) local n = number_arg(arg, "maxlen", path) return function(v) return #v <= n end end,
    len = function(arg, path) local n = number_arg(arg, "len", path) return function(v) return #v == n end end,
    min = function(arg, path)
        local n = number_arg(arg, "min", path)
        return function(v) local x = tonumber(v) return x ~= nil and x >= n end
    end,
    max = function(arg, path)
        local n = number_arg(arg, "max", path)
        return function(v) local x = tonumber(v) return x ~= nil and x <= n end
    end,
    range = function(arg, path)
        local a, b = (arg or ""):match("^%s*(%-?[%d.]+)%s*,%s*(%-?[%d.]+)%s*$")
        if not a then bad(path, "range(a,b): two numbers expected") end
        a, b = tonumber(a), tonumber(b)
        return function(v) local x = tonumber(v) return x ~= nil and x >= a and x <= b end
    end,
    datetime = function(arg, path)
        if not arg or arg == "" then bad(path, "datetime(format): a format expected") end
        return date_checker(arg, path)
    end,
    pattern = function(arg, path)
        if not arg or arg == "" then bad(path, "pattern(p): a Lua pattern expected") end
        if not pcall(string.find, "", arg) then bad(path, "pattern: a malformed Lua pattern") end
        return function(v) return v:find(arg) ~= nil end
    end,
    -- PCRE2 only when the program loaded @std.regex (its 940 KB are not
    -- carried by every server); `pattern` needs nothing.
    regex = function(arg, path)
        local regex = package.loaded["@std.regex"]
        if not regex then bad(path, "regex(...) needs require(\"@std.regex\") in the program (or use pattern(...))") end
        local re, message = regex.compile(arg or "")
        if not re then bad(path, "regex: " .. tostring(message)) end
        return function(v) return re:test(v) end
    end,
}

-- Patterns ---------------------------------------------------------------------------

-- The constraints of "<a;b(x)>" starting at `i` (the "<"): a list of
-- {name, arg}, and the index after ">".
local function parse_constraints(s, i, path)
    local list, depth, current, j = {}, 0, {}, i + 1
    while j <= #s do
        local c = s:sub(j, j)
        if c == "\\" then
            current[#current + 1] = s:sub(j + 1, j + 1)
            j = j + 2
        else
            if c == "(" then depth = depth + 1 elseif c == ")" then depth = depth - 1 end
            if depth == 0 and (c == ";" or c == ">") then
                local text = table.concat(current)
                local name, arg = text:match("^%s*([%a_][%w_]*)%s*%((.*)%)%s*$")
                if not name then name = text:match("^%s*([%a_][%w_]*)%s*$") end
                if not name then bad(path, ("a malformed constraint %q"):format(text)) end
                list[#list + 1] = {name, arg}
                current = {}
                if c == ">" then return list, j + 1 end
            else
                current[#current + 1] = c
            end
            j = j + 1
        end
    end
    bad(path, "a constraint without its closing \">\"")
end

-- One segment of a pattern: its tokens (strings, {param}, {wild}).
local function parse_segment(seg, path)
    if seg == "*" or seg == "+" then return {{wild = seg}} end
    local tokens, i, literal = {}, 1, {}
    while i <= #seg do
        local c = seg:sub(i, i)
        if c == ":" then
            if #literal > 0 then tokens[#tokens + 1] = table.concat(literal) literal = {} end
            local name = seg:match("^[%a_][%w_]*", i + 1)
            if not name then bad(path, "a \":\" without a parameter name") end
            local token = {param = name, constraints = {}}
            i = i + 1 + #name
            if seg:sub(i, i) == "<" then token.constraints, i = parse_constraints(seg, i, path) end
            if seg:sub(i, i) == "?" then
                token.optional = true
                i = i + 1
            end
            tokens[#tokens + 1] = token
        elseif c == "*" or c == "+" then
            bad(path, "a wildcard is a whole segment (\"/*\" or \"/+\")")
        else
            literal[#literal + 1] = c
            i = i + 1
        end
    end
    if #literal > 0 then tokens[#tokens + 1] = table.concat(literal) end
    for k, token in ipairs(tokens) do
        if type(token) == "table" and token.optional and #tokens > 1 then
            bad(path, "an optional parameter is a whole segment (\"/:name?\")")
        end
        if type(token) == "table" and type(tokens[k + 1]) == "table" then
            bad(path, "two parameters need a literal between them (\":from-:to\")")
        end
    end
    return tokens
end

local function escape(s)
    return (s:gsub("%W", "%%%0"))
end

---A router.
---@class std.http.router
---@field package tree table
---@field package domains table[]
---@field package names table<string, table>
---@field package list table[]
---@field package constraints table<string, function>
---@field package statics table<string, table>
---@field package strict_routing boolean
---@field package case_sensitive boolean
local Router = {}
Router.__index = Router

-- Compiles a dynamic segment: a function(raw segment) -> {values} or nil.
local function compile(self, tokens, path)
    for _, token in ipairs(tokens) do
        if type(token) == "table" and token.param then
            local checks = {}
            for _, c in ipairs(token.constraints) do
                local make = self.constraints[c[1]]
                if not make then bad(path, ("unknown constraint %q"):format(c[1])) end
                checks[#checks + 1] = make(c[2], path)
            end
            token.checks = checks
        end
    end
    if #tokens == 1 then return nil end   -- a whole-segment parameter: no pattern
    local parts = {"^"}
    for k, token in ipairs(tokens) do
        if type(token) == "string" then
            parts[#parts + 1] = escape(token)
        else
            parts[#parts + 1] = k == #tokens and "(.+)" or "(.-)"
        end
    end
    parts[#parts + 1] = "$"
    return table.concat(parts)
end

local function new_node()
    return {static = {}, dynamic = {}, wild = {}, routes = {}}
end

local function decode(s)
    return (url.decode(s))
end

-- Fills `params` from a dynamic child matching `seg`: true, or false.
-- The values of a segment with several parameters, scanned in one pass:
-- each parameter ends at the first occurrence of the literal after it (at
-- least one character), the last takes the rest (review: the old
-- "(.-)lit(.-)" patterns backtracked in cubic time).
local function scan(tokens, seg)
    local values, pos = {}, 1
    for k, token in ipairs(tokens) do
        if type(token) == "string" then
            if seg:sub(pos, pos + #token - 1) ~= token then return nil end
            pos = pos + #token
        else
            local after = tokens[k + 1]
            if after == nil then
                values[#values + 1] = seg:sub(pos)
                pos = #seg + 1
            else
                local at = seg:find(after, pos + 1, true)
                if not at then return nil end
                values[#values + 1] = seg:sub(pos, at - 1)
                pos = at
            end
        end
    end
    if pos ~= #seg + 1 then return nil end
    return values
end

local function match_dynamic(child, seg, params)
    local tokens = child.tokens
    local values
    if child.lua_pattern then
        values = scan(tokens, seg)
        if not values then return false end
    else
        if seg == "" then return false end
        values = {seg}
    end
    local k = 0
    for _, token in ipairs(tokens) do
        if type(token) == "table" then
            k = k + 1
            local value = decode(values[k])
            if value == "" then return false end
            for _, check in ipairs(token.checks) do
                if not check(value) then return false end
            end
            params[token.param] = value
        end
    end
    return true
end

local function route_for(node, method)
    local routes = node.routes
    local route = routes[method]
    if not route and method == "HEAD" then route = routes.GET end
    return route or routes.ALL
end

-- Depth-first search from `node` at segment `i`; `method` nil accepts any
-- node with routes. Returns the node and its route.
local function search(self, node, segs, i, params, method)
    -- A bound on the work of one match, whatever the routes and the path.
    segs.budget = segs.budget - 1
    if segs.budget < 0 then return nil end
    if i > #segs then
        if method == nil then
            if next(node.routes) then return node end
        else
            local route = route_for(node, method)
            if route then return node, route end
        end
    else
        local seg = segs[i]
        local key = decode(seg)
        if not self.case_sensitive then key = key:lower() end
        local child = node.static[key]
        if child then
            local found, route = search(self, child, segs, i + 1, params, method)
            if found then return found, route end
        end
        for _, dyn in ipairs(node.dynamic) do
            local saved = {}
            for k, v in pairs(params) do saved[k] = v end
            if match_dynamic(dyn, seg, params) then
                local found, route = search(self, dyn.node, segs, i + 1, params, method)
                if found then return found, route end
            end
            for k in pairs(params) do params[k] = saved[k] end
        end
    end
    -- An optional parameter may be absent.
    for _, dyn in ipairs(node.dynamic) do
        if dyn.optional then
            local found, route = search(self, dyn.node, segs, i, params, method)
            if found then return found, route end
        end
    end
    -- Wildcards take the rest (the longest first, as far as it can end).
    for _, w in ipairs(node.wild) do
        local min = w.kind == "+" and i or i - 1
        -- A wildcard at the end of its routes takes everything at once.
        if not next(w.node.static) and not next(w.node.dynamic) and not next(w.node.wild) then min = #segs end
        for j = #segs, min, -1 do
            -- The value as the client wrote it, from the path itself.
            local value = j >= i and segs.path:sub(segs.starts[i], segs.starts[j] + #segs[j] - 1) or ""
            if not (w.kind == "+" and value == "") then
                local found, route = search(self, w.node, segs, j + 1, params, method)
                if found then
                    params[w.kind] = decode(value)
                    return found, route
                end
            end
            if segs.budget < 0 then return nil end
        end
    end
    return nil
end

-- The segments of a path (no leading slash; a trailing one dropped unless
-- strict).
local MAX_SEGMENTS = 128
local BUDGET = 10000

local function split(self, path)
    if not self.strict_routing and #path > 1 and path:sub(-1) == "/" then path = path:sub(1, -2) end
    local segs = {path = path, starts = {}, budget = BUDGET}
    if path == "/" then return segs end
    local pos = 2
    while true do
        local stop = path:find("/", pos, true)
        segs[#segs + 1] = path:sub(pos, (stop or #path + 1) - 1)
        segs.starts[#segs] = pos
        if #segs > MAX_SEGMENTS then return nil end
        if not stop then break end
        pos = stop + 1
    end
    return segs
end

---Adds a route: `handlers` for `method` ("ALL" for every one) on `path`,
---in `domain` (from `router:domain`) or for every host. Returns the route
---({method, path, handlers, tokens}).
function Router:add(method, path, handlers, domain)
    if type(path) ~= "string" or path:sub(1, 1) ~= "/" then bad(path, "a path starting with \"/\" expected") end
    local tree = domain and domain.tree or self.tree
    local node, seen, all_tokens = tree, {}, {}
    local segments = split(self, path)
    if not segments then return bad(path, ("more than %d segments"):format(MAX_SEGMENTS)) end
    for _, seg in ipairs(segments) do
        local tokens = parse_segment(seg, path)
        all_tokens[#all_tokens + 1] = tokens
        for _, token in ipairs(tokens) do
            if type(token) == "table" then
                local name = token.param or token.wild
                if seen[name] then bad(path, ("the parameter %q appears twice"):format(name)) end
                seen[name] = true
            end
        end
        if #tokens == 1 and type(tokens[1]) == "string" then
            local key = self.case_sensitive and tokens[1] or tokens[1]:lower()
            node.static[key] = node.static[key] or new_node()
            node = node.static[key]
        elseif tokens[1].wild then
            local found
            for _, w in ipairs(node.wild) do if w.kind == tokens[1].wild then found = w end end
            if not found then
                found = {kind = tokens[1].wild, node = new_node()}
                node.wild[#node.wild + 1] = found
            end
            node = found.node
        else
            local found
            for _, dyn in ipairs(node.dynamic) do if dyn.template == seg then found = dyn end end
            if not found then
                found = {template = seg, tokens = tokens, node = new_node(), optional = tokens[1].optional}
                found.lua_pattern = compile(self, tokens, path)
                node.dynamic[#node.dynamic + 1] = found
            end
            node = found.node
        end
    end
    if node.routes[method] then bad(path, ("%s %s is already a route"):format(method, path)) end
    local route = {method = method, path = path, handlers = handlers, tokens = all_tokens, domain = domain}
    local static = not domain
    for _, tokens in ipairs(all_tokens) do
        if #tokens ~= 1 or type(tokens[1]) ~= "string" then static = false end
    end
    if static then
        local key = "/" .. table.concat(segments, "/")
        if not self.case_sensitive then key = key:lower() end
        if self.strict_routing and #key > 1 and path:sub(-1) == "/" then key = key .. "/" end
        self.statics[key] = node
    end
    node.routes[method] = route
    self.list[#self.list + 1] = route
    return route
end

---Registers a route's name (set as `route.name`) for url_for.
function Router:named(route)
    if self.names[route.name] and self.names[route.name] ~= route then
        error(("http: a route is already named %q"):format(route.name), 3)
    end
    self.names[route.name] = route
end

---Adds a constraint: `make(arg, path)` returns a checker, or a plain
---checker `fn(value, arg)` (wrapped).
function Router:constraint(name, fn)
    self.constraints[name] = function(arg) return function(v) return fn(v, arg) end end
end

local function host_of(host)
    if not host then return nil end
    host = host:lower()
    if host:sub(1, 1) == "[" then return host:match("^(%[[^%]]*%])") end
    return (host:gsub(":%d*$", ""))
end

---The route for a request: route, params, domain params; or nil and the
---methods the path allows (nil when no route has that path).
---@param method string
---@param path string
---@param host? string
function Router:match(method, path, host)
    -- Fully static routes are found by their path at once (the usual "/"
    -- or "/health"), when no domain could claim the request first.
    if #self.domains == 0 and not path:find("%", 1, true) then
        local key = path
        if not self.strict_routing and #key > 1 and key:sub(-1) == "/" then key = key:sub(1, -2) end
        if not self.case_sensitive then key = key:lower() end
        local node = self.statics[key]
        if node then
            local route = route_for(node, method)
            if route then return route, {}, {} end
        end
    end
    local segs = split(self, path)
    if not segs then return nil end   -- more segments than any route has: not found
    local allowed
    host = host_of(host)
    local function try(tree)
        local params = {}
        segs.budget = BUDGET
        local node, route = search(self, tree, segs, 1, params, method)
        if node then return route, params end
        if not allowed then
            segs.budget = BUDGET
            local any = search(self, tree, segs, 1, {}, nil)
            if any then
                allowed = {}
                local set = {}
                for m in pairs(any.routes) do
                    if m == "ALL" then for _, x in ipairs(METHODS) do set[x] = true end else set[m] = true end
                end
                if set.GET then set.HEAD = true end
                for m in pairs(set) do allowed[#allowed + 1] = m end
                table.sort(allowed)
            end
        end
    end
    if host then
        for _, domain in ipairs(self.domains) do
            local values = {host:match(domain.pattern)}
            if #values > 0 then
                local route, params = try(domain.tree)
                if route then
                    local captured = {}
                    for k, name in ipairs(domain.names) do captured[name] = values[k] end
                    return route, params, captured
                end
            end
        end
    end
    local route, params = try(self.tree)
    if route then return route, params, {} end
    return nil, allowed
end

---A domain: routes added with it match only hosts like `pattern`
---(`":tenant.example.com"`; parameters are whole labels).
function Router:domain(pattern)
    if type(pattern) ~= "string" or pattern == "" then error("http: domain: a host pattern expected", 3) end
    local names, parts = {}, {}
    for label in pattern:lower():gmatch("[^.]+") do
        local name = label:match("^:([%a_][%w_]*)$")
        if name then
            names[#names + 1] = name
            parts[#parts + 1] = "([^.]+)"
        elseif label:find(":", 1, true) then
            error(("http: domain %q: a parameter is a whole label"):format(pattern), 3)
        else
            parts[#parts + 1] = escape(label)
        end
    end
    local domain = {pattern = "^" .. table.concat(parts, "%.") .. "$", names = names, tree = new_node(),
                    text = pattern}
    self.domains[#self.domains + 1] = domain
    return domain
end

---The path of the route named `name` with `params`, and `opts.query`.
function Router:url_for(name, params, opts)
    local route = self.names[name]
    if not route then error(("http: url_for: no route named %q"):format(tostring(name)), 3) end
    params = params or {}
    local segs = {}
    for _, tokens in ipairs(route.tokens) do
        local out, skip = {}, false
        for _, token in ipairs(tokens) do
            if type(token) == "string" then
                out[#out + 1] = url.encode(token)
            elseif token.wild then
                local value = params[token.wild]
                if value == nil or value == "" then
                    if token.wild == "+" then
                        error(("http: url_for %q: the parameter \"+\" is missing"):format(name), 3)
                    end
                else
                    -- Empty pieces are dropped: a value "/evil.com/x" must not
                    -- make "//evil.com/x" (a URL of another host).
                    local pieces = {}
                    for piece in tostring(value):gmatch("[^/]+") do pieces[#pieces + 1] = url.encode(piece) end
                    out[#out + 1] = table.concat(pieces, "/")
                end
                if #out == 0 then skip = true end
            else
                local value = params[token.param]
                if value == nil then
                    if token.optional then
                        skip = true
                    else
                        error(("http: url_for %q: the parameter %q is missing"):format(name, token.param), 3)
                    end
                else
                    value = tostring(value)
                    for k, check in ipairs(token.checks) do
                        if not check(value) then
                            error(("http: url_for %q: %q does not satisfy %s"):format(name, value,
                                                                                    token.constraints[k][1]), 3)
                        end
                    end
                    out[#out + 1] = url.encode(value)
                end
            end
        end
        if not skip then segs[#segs + 1] = table.concat(out) end
    end
    local path = "/" .. table.concat(segs, "/")
    if opts and opts.query and next(opts.query) then path = path .. "?" .. url.query.encode(opts.query) end
    return path
end

---Every route, in the order added.
function Router:routes()
    return self.list
end

---Removes the routes on `path` (for `method`, or every one).
function Router:remove(path, method)
    local kept = {}
    for _, route in ipairs(self.list) do
        if route.path == path and (method == nil or route.method == method) then
            local tree = route.domain and route.domain.tree or self.tree
            local node = tree
            for _, seg in ipairs(split(self, path) or {}) do
                local tokens = parse_segment(seg, path)
                if #tokens == 1 and type(tokens[1]) == "string" then
                    node = node.static[self.case_sensitive and tokens[1] or tokens[1]:lower()]
                elseif tokens[1].wild then
                    for _, w in ipairs(node.wild) do if w.kind == tokens[1].wild then node = w.node end end
                else
                    for _, dyn in ipairs(node.dynamic) do if dyn.template == seg then node = dyn.node end end
                end
            end
            node.routes[route.method] = nil
            if not next(node.routes) then
                for key, n in pairs(self.statics) do
                    if n == node then self.statics[key] = nil end
                end
            end
            if route.name and self.names[route.name] == route then self.names[route.name] = nil end
        else
            kept[#kept + 1] = route
        end
    end
    self.list = kept
end

---A router: `opts.strict_routing` ("/a/" and "/a" differ), `opts.case_sensitive`.
function M.new(opts)
    opts = opts or {}
    local constraints = {}
    for name, make in pairs(BUILTIN) do constraints[name] = make end
    return setmetatable({tree = new_node(), domains = {}, names = {}, list = {}, constraints = constraints, statics = {},
                         strict_routing = opts.strict_routing or false,
                         case_sensitive = opts.case_sensitive or false}, Router)
end

return M

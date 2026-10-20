-- @std.http's content middlewares (docs/specs/std-http.md, "Middleware"):
-- compress, decompress, static, favicon. Content encodings follow what the
-- program loaded (decision 17). Internal: the API is
-- @std.http.middleware.

local crypto = require("@std.crypto")
local fs = require("@std.fs")
local gzip = require("@std.compress.gzip")
local http = require("@std.http")
local mime = require("@std.mime")
local negotiate = require("@std.http.internal.negotiate")
local options = require("@std.http.internal.options")
local url = require("@std.url")
local zlib = require("@std.compress.zlib")

local M = {}

local bad = options.bad

-- The encodings available: gzip and deflate always, br and zstd when the
-- program loaded their modules; in the server's order of preference.
local function encoders()
    local list, names = {gzip = gzip, deflate = zlib}, {}
    if package.loaded["@std.compress.brotli"] then
        list.br = package.loaded["@std.compress.brotli"]
        names[#names + 1] = "br"
    end
    if package.loaded["@std.compress.zstd"] then
        list.zstd = package.loaded["@std.compress.zstd"]
        names[#names + 1] = "zstd"
    end
    names[#names + 1] = "gzip"
    names[#names + 1] = "deflate"
    return list, names
end

local function compressible(content_type)
    if not content_type then return false end
    local t = content_type:match("^%s*([^;%s]+)")
    if not t then return false end
    t = t:lower()
    if t:match("^text/") or t:match("%+json$") or t:match("%+xml$") then return true end
    return mime.compressible(t) == true
end

---Compresses answers with the encoding the client accepts (br and zstd
---when the program loaded them, gzip, deflate): bodies of `min_size`
---bytes or more (1024) and streams, of compressible types; never a 204,
---304 or 206, a HEAD, or an answer that has a Content-Encoding. Adds Vary:
---Accept-Encoding. `level` for every format.
---@param opts? {min_size?: integer, level?: integer}
function M.compress(opts)
    opts = options.check(opts, {min_size = true, level = true}, "middleware.compress")
    local min_size = opts.min_size or 1024
    return function(c, next)
        local res = next()
        local h = res.headers
        if res.file or c:method() == "HEAD" or res.status == 204 or res.status == 304 or res.status == 206
            or h:get("Content-Encoding") or not compressible(h:get("Content-Type")) then
            return res
        end
        h:add("Vary", "Accept-Encoding")
        local list, names = encoders()
        -- No Accept-Encoding: nothing is compressed (a client that says
        -- nothing may decode nothing, whatever RFC 9110 allows).
        local accept = c:header("Accept-Encoding")
        local chosen = accept and negotiate.encoding(accept, names)
        if not chosen or chosen == "identity" then return res end
        local format = list[chosen]
        local level = opts.level and {level = opts.level} or nil
        if res.stream then
            local source = res.stream
            res.stream = function(write)
                local stream = format.compressor(level)
                source(function(data)
                    -- Each write is flushed: an event stream arrives as it is sent.
                    local out = assert(stream:write(data)) .. assert(stream:flush())
                    if out ~= "" then return write(out) end
                    return true
                end)
                local tail = assert(stream:finish())
                if tail ~= "" then write(tail) end
            end
        elseif res.body and #res.body >= min_size then
            res.body = format.compress(res.body, level)
        else
            return res
        end
        h:set("Content-Encoding", chosen)
        h:remove("Content-Length")
        local etag = h:get("ETag")
        if etag and not etag:match("^W/") then h:set("ETag", "W/" .. etag) end
        return res
    end
end

---Decodes request bodies sent with a Content-Encoding (gzip, deflate, and
---br or zstd when loaded) within the body limit (a bomb is a 413); an
---encoding it does not know is a 415.
---@param opts? {}
function M.decompress(opts)
    options.check(opts, {}, "middleware.decompress")
    return function(c, next)
        local encoding = c:header("Content-Encoding")
        if not encoding or encoding:lower() == "identity" then return next() end
        local list = encoders()
        local format = list[encoding:lower():match("^%s*(%S+)%s*$") or ""]
        if not format then return http.error.unsupported_media_type("Content-Encoding " .. encoding .. " is not supported") end
        local limit = c._info.settings and c._info.settings.limits.body_bytes or c.app.body_limit
        if c._limit and c._limit < limit then limit = c._limit end
        c._decoder = format.decompressor({max = limit})
        return next()
    end
end

-- static ----------------------------------------------------------------------------

-- The relative path of a request below `prefix`, decoded and checked: nil
-- for anything that could leave the root (".." segments, NUL, backslash),
-- or a dotfile when hidden.
local function relative(path, prefix, dotfiles)
    if prefix and prefix ~= "/" then
        if path:sub(1, #prefix) ~= prefix then return nil end
        path = path:sub(#prefix + 1)
    end
    local segments = {}
    for raw in path:gmatch("[^/]+") do
        local seg = url.decode(raw)
        if seg == ".." or seg == "." or seg:find("[%z\\/]") then return nil end
        if not dotfiles and seg:sub(1, 1) == "." then return nil end
        segments[#segments + 1] = seg
    end
    return table.concat(segments, "/"), path:sub(-1) == "/" or path == ""
end

local function type_of(name)
    local t = mime.type(name) or "application/octet-stream"
    if (t:match("^text/") or t == "application/json" or t == "application/xml") and not t:find("charset") then
        t = t .. "; charset=utf-8"
    end
    return t
end

---Serves files under the prefix it was added with (`app:use("/assets",
---mw.static("public"))`): from a directory, or an @std.embed file system
---(`root`: its directory inside). `index` ("index.html") for directories;
---`spa` (a file answered for GET paths that have no file: a single-page
---app); `max_age` (Cache-Control seconds); `precompressed` (true: a `.br`,
---`.zst` or `.gz` next to a file is sent when accepted); `dotfiles`
---(false). Paths never leave the root. What it does not find goes on to
---the routes.
---@param source string|table
---@param opts? {root?: string, index?: string|false, spa?: string, max_age?: integer, precompressed?: boolean, dotfiles?: boolean, prefix?: string}
function M.static(source, opts)
    opts = options.check(opts, {root = true, index = true, spa = true, max_age = true, precompressed = true,
                                dotfiles = true, prefix = true}, "middleware.static")
    local embedded = type(source) == "table"
    if not embedded and type(source) ~= "string" then bad("middleware.static", "a directory or a file system expected") end
    if embedded and (type(source.read) ~= "function") then bad("middleware.static", "a file system with read expected") end
    local base = embedded and (opts.root and opts.root:gsub("/$", "") .. "/" or "") or (source --[[@as string]]):gsub("/$", "") .. "/"
    local index = opts.index == nil and "index.html" or opts.index
    local cache_control = opts.max_age and ("public, max-age=%d"):format(opts.max_age)
    local precompressed = opts.precompressed ~= false

    -- A file that is really below the directory: a symbolic link inside it
    -- (an upload folder, an unpacked archive) never serves what is outside.
    local root_real
    local function inside(path)
        root_real = root_real or fs.realpath(source --[[@as string]])
        local full = root_real and fs.realpath(path)
        return full ~= nil and full:sub(1, #root_real + 1) == root_real .. "/"
    end

    local function is_file(path)
        if embedded then
            local data = source:read(path)
            return data ~= nil
        end
        local info = fs.stat(path)
        return info ~= nil and info.type == "file" and inside(path)
    end

    local function serve_file(c, path, name)
        if cache_control then c:set_header("Cache-Control", cache_control) end
        if embedded then
            local data = source:read(path)
            c:set_header("Content-Type", type_of(name))
            c:set_header("ETag", ('"%s"'):format(crypto.hash("sha256", data):sub(1, 32)))
            if c:fresh() then return c:status(304):empty() end
            return c:send(data)
        end
        c:append_header("Vary", "Accept-Encoding")
        if precompressed then
            local _, names = encoders()
            local available = {}
            for _, enc in ipairs(names) do
                local ext = ({br = ".br", zstd = ".zst", gzip = ".gz"})[enc]
                if ext and is_file(path .. ext) then available[#available + 1] = enc end
            end
            local accept = c:header("Accept-Encoding")
            if #available > 0 and accept then
                local chosen = negotiate.encoding(accept, available)
                if chosen and chosen ~= "identity" then
                    c:set_header("Content-Encoding", chosen)
                    return c:send_file(path .. ({br = ".br", zstd = ".zst", gzip = ".gz"})[chosen], {type = type_of(name)})
                end
            end
        end
        return c:send_file(path, {type = type_of(name)})
    end

    return function(c, next)
        local method = c:method()
        if method ~= "GET" and method ~= "HEAD" then return next() end
        local rel, dir = relative(c:path(), opts.prefix or c._prefix, opts.dotfiles)
        if not rel then return next() end
        local path = base .. rel
        if rel ~= "" and not dir and is_file(path) then return serve_file(c, path, rel) end
        if index then
            local candidate = (rel == "" and base or path .. "/") .. index
            if is_file(candidate) then return serve_file(c, candidate, index) end
        end
        if opts.spa and not rel:match("%.[%w]+$") then
            local fallback = base .. opts.spa
            if is_file(fallback) then return serve_file(c, fallback, opts.spa) end
        end
        return next()
    end
end

---Answers /favicon.ico from `path` (read once; cached a day by clients),
---or with 204 when there is none (no 404s in the logs).
---@param path? string
function M.favicon(path)
    local data
    if path ~= nil then
        if type(path) ~= "string" then bad("middleware.favicon", "a path expected") end
        data = assert(fs.read(path))
    end
    return function(c, next)
        if c:path() ~= "/favicon.ico" then return next() end
        local method = c:method()
        if method ~= "GET" and method ~= "HEAD" then return next() end
        if not data then return c:status(204):empty() end
        c:set_header("Cache-Control", "public, max-age=86400")
        return c:type("ico"):send(data)
    end
end

return M

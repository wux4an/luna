-- `luna doc --serve` (internals/specs/luna-doc.md): the site built in memory and
-- served on localhost with @std.http; fs.watch rebuilds it when a watched
-- file changes, and the pages that changed reload by server-sent events
-- at the same scroll position. A build that fails keeps the last site and
-- shows its error, with luna's code, at the top of every page until a
-- build works again. Nothing is written to the disk.
local async = require("@std.async")
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")

local serve = {}

-- What every served page gets before </body>: the reload, which keeps
-- the scroll (only for the pages that changed).
local RELOAD = [[
<script>(function () {
  var key = "luna-doc-scroll:" + location.pathname;
  try {
    var y = sessionStorage.getItem(key);
    if (y !== null) {
      sessionStorage.removeItem(key);
      addEventListener("load", function () { scrollTo(0, +y); });
    }
  } catch (e) {}
  var page = decodeURIComponent(location.pathname.replace(/^\//, "")) || "index.html";
  var events = new EventSource("/_luna/events");
  events.addEventListener("reload", function (e) {
    var d = JSON.parse(e.data);
    if (d.all || d.changed.indexOf(page) >= 0) {
      try { sessionStorage.setItem(key, String(scrollY)); } catch (x) {}
      location.reload();
    }
  });
})();</script>
]]

local STYLE = "position:sticky;top:0;z-index:100;margin:0;padding:12px 16px;background:#5c1a1a;color:#fff;"
  .. "font:14px/1.5 ui-monospace,monospace;white-space:pre-wrap"

---A page as served: the build's error (if any) at the top, the reload
---script at the end.
---@param text string
---@param err? string
---@return string
function serve.page(text, err)
  local html = require("luna.cmd.doc.html")
  if err then
    local banner = '<pre role="alert" style="' .. STYLE .. '">' .. html.escape(err) .. "</pre>\n"
    text = text:gsub("(<body[^>]*>)", function(body) return body .. "\n" .. banner end, 1)
  end
  local at = text:find("</body>", 1, true)
  if not at then return text .. RELOAD end
  return text:sub(1, at - 1) .. RELOAD .. text:sub(at)
end

---The pages of `new` whose text is not `old`'s (or that `old` lacks).
---@param old table<string, string>
---@param new table<string, string>
---@return string[]
function serve.changed(old, new)
  local out = {}
  for path, text in pairs(new) do
    if old[path] ~= text then out[#out + 1] = path end
  end
  table.sort(out)
  return out
end

---Only pages asked for as localhost: a page of another site that rebinds
---its name to 127.0.0.1 gets nothing (the sources are served).
---@param c table
---@param nxt function
function serve.localhost_only(c, nxt)
  local host = (c:header("Host") or ""):lower():gsub(":%d+$", "")
  if host ~= "localhost" and host ~= "127.0.0.1" and host ~= "[::1]" then
    return c:status(421):text(t("luna doc serves localhost only"))
  end
  return nxt()
end

---Listens on 127.0.0.1, from `port` up to 20 more when it is taken;
---`say(port)` is called once, with the port that was bound.
---@param app table
---@param port integer
---@param say fun(port: integer)
---@return true? ok
---@return string? err
---@return string? code
function serve.listen(app, port, say)
  app:on("listen", function(info)
    say(info and info.addresses and info.addresses[1] and info.addresses[1].port)
  end)
  for p = port, port + 20 do
    local ok, err, code = app:listen("127.0.0.1:" .. p, { banner = false, shutdown_timeout = 1 })
    if ok then return true end
    if code ~= "address_in_use" then return nil, err, code end
  end
  return nil, t("no free port from {port} to the 20 ports after it", { port = port }), "address_in_use"
end

---The Content-Type of a file served as it is.
local function content_type(path)
  local kind = require("@std.mime").type(path) or "application/octet-stream"
  return kind:match("^text/") and kind .. "; charset=utf-8" or kind
end

---The file `url_path` names inside `dir` (a directory gives its
---index.html), or nil: a `..`, a backslash or a NUL in the path, and a link
---that leads out of `dir`, find nothing.
---@param dir string a real path
---@param url_path string
---@return string? file
function serve.resolve(dir, url_path)
  if url_path:find("[%z\\]") then return nil end
  for part in url_path:gmatch("[^/]+") do
    if part == ".." then return nil end
  end
  if url_path == "" or url_path:sub(-1) == "/" then url_path = url_path .. "index.html" end
  local real = fs.realpath(dir .. "/" .. url_path)
  if not real or real:sub(1, #dir + 1) ~= dir .. "/" then return nil end
  if fs.is_dir(real) then real = fs.realpath(real .. "/index.html") end
  if not real or real:sub(1, #dir + 1) ~= dir .. "/" or not fs.is_file(real) then return nil end
  return real
end

---The file of `url_path` as stored in `dir`: the file itself, or its
---`.br` or `.gz` (the tour's site is stored compressed). Returns the file
---and its encoding (`"br"`, `"gzip"`), nil for a file as it is. The same
---refusals as `serve.resolve`.
---@param dir string a real path
---@param url_path string
---@return string? file
---@return string? encoding
function serve.resolve_stored(dir, url_path)
  local function try(path)
    local file = serve.resolve(dir, path)
    if file then return file end
    for suffix, encoding in pairs({ [".br"] = "br", [".gz"] = "gzip" }) do
      -- (a directory named like the file is no file: resolve finds files only)
      local packed = serve.resolve(dir, path .. suffix)
      if packed and not fs.is_dir(packed) then return packed, encoding end
    end
  end
  if url_path:find("[%z\\]") then return nil end
  for part in url_path:gmatch("[^/]+") do
    if part == ".." then return nil end
  end
  if url_path == "" or url_path:sub(-1) == "/" then url_path = url_path .. "index.html" end
  local file, encoding = try(url_path)
  if file then return file, encoding end
  -- A directory without its slash: its index.
  local real = fs.realpath(dir .. "/" .. url_path)
  if real and real:sub(1, #dir + 1) == dir .. "/" and fs.is_dir(real) then return try(url_path .. "/index.html") end
  return nil
end

---Whether an `Accept-Encoding` header takes `encoding` (`q=0` refuses it).
---@param header? string
---@param encoding string
---@return boolean
function serve.accepts(header, encoding)
  for item in (header or ""):gmatch("[^,]+") do
    local name, params = item:match("^%s*([%w%-%*]+)%s*(.-)%s*$")
    if name and name:lower() == encoding then
      local q = params:match(";%s*q%s*=%s*([%d%.]+)")
      return q == nil or (tonumber(q) or 0) > 0
    end
  end
  return false
end

---`luna --tour`: the directory `opts.dir`, built before, served as it is
---on localhost until the process is stopped (INT, TERM). A file stored as
---`<path>.br` or `<path>.gz` is sent as it is, with `Content-Encoding`, to
---a client whose `Accept-Encoding` takes it, and decompressed for the others.
---`opts`: `dir`, `port` (the first one tried), `out` (where it says its address).
---@param opts {dir: string, port: integer, out: file*}
---@return true? ok
---@return string? err
---@return string? code
function serve.static(opts)
  local server = require("@std.http.server")
  local dir = fs.realpath(opts.dir) or opts.dir
  local app = server.app({ name = "luna" })
  app:use(serve.localhost_only)
  app:get("/*", function(c)
    local path = c:param("*") or ""
    local file, encoding = serve.resolve_stored(dir, path)
    local text = file and fs.read(file)
    if not text then return c:status(404):text(t("the site has no page at {path}", { path = path })) end
    c:set_header("Content-Type", content_type(encoding and file:gsub("%.%w+$", "") or file))
    if encoding then
      c:set_header("Vary", "Accept-Encoding")
      if serve.accepts(c:header("Accept-Encoding"), encoding) then
        c:set_header("Content-Encoding", encoding)
      else
        local codec = require(encoding == "br" and "@std.compress.brotli" or "@std.compress.gzip")
        local plain, err = codec.decompress(text, { max = false })
        if not plain then return c:status(500):text(err or "decompress") end
        text = plain
      end
    end
    return c:send(text)
  end)
  return serve.listen(app, opts.port, function(port)
    opts.out:write(t("luna: the tour of luna's documentation is at http://localhost:{port}/ (Ctrl-C stops it)",
      { port = port }), "\n")
    opts.out:flush()
  end)
end

---Serves until the process is stopped (INT, TERM). `opts`: `build`
---(a function: `{files, copies}`, or nil and an error with its code),
---`watch` (`{path, recursive}`, what makes it rebuild), `port` (the first
---one tried: up to 20 more after it), `out` (where it says its address).
---@param opts {build: fun(): (table?, string?, string?), watch: {path: string, recursive?: boolean}[], port: integer, out: file*}
---@return true? ok
---@return string? err
---@return string? code
function serve.run(opts)
  local server = require("@std.http.server")
  local mime = require("@std.mime")
  local json = require("@std.json")
  local state = { files = {}, copies = {}, err = nil, event = async.event(), data = nil }

  local function build()
    local ok, built, err, code = pcall(opts.build)
    if not ok then built, err, code = nil, tostring(built), nil end
    local before_err = state.err
    if built then
      local changed = serve.changed(state.files, built.files)
      -- A copied file (the project's CSS, its logo) counts by its size
      -- and time: every page shows it.
      local stamps = {}
      for path, source in pairs(built.copies) do
        local info = fs.stat(source)
        stamps[path] = info and (info.size .. ":" .. tostring(info.mtime)) or ""
      end
      local copies_changed = state.stamps ~= nil and #serve.changed(state.stamps, stamps) > 0
      state.stamps = stamps
      state.files, state.copies, state.err = built.files, built.copies, nil
      return { changed = changed, all = before_err ~= nil or copies_changed }
    end
    state.err = (code and ("error[" .. code .. "]: ") or "error: ") .. tostring(err)
    return { changed = {}, all = state.err ~= before_err }
  end
  -- Tells the pages: every waiting stream gets this rebuild's news.
  -- Each rebuild's news is kept by its number, so a stream still sending
  -- one rebuild's news when the next ends misses none of them.
  state.history, state.version = {}, 0
  local function announce(news)
    if #news.changed == 0 and not news.all then return end
    local event = state.event
    state.version = state.version + 1
    state.history[state.version] = news
    state.history[state.version - 50] = nil
    state.event = async.event()
    event:set()
  end
  -- What changed since rebuild `seen` (every page when that is too old).
  local function since(seen)
    local changed, set, all = {}, {}, false
    for v = seen + 1, state.version do
      local news = state.history[v]
      if not news or news.all then all = true end
      for _, page in ipairs(news and news.changed or {}) do
        if not set[page] then set[page], changed[#changed + 1] = true, page end
      end
    end
    table.sort(changed)
    return json.encode({ changed = json.array(changed), all = all })
  end

  build()
  local app = server.app({ name = "luna doc" })
  app:use(serve.localhost_only)
  app:get("/_luna/events", function(c)
    return c:sse(function(send)
      local seen = state.version
      while true do
        if state.version == seen then state.event:wait() end
        local now = state.version
        if not send({ event = "reload", data = since(seen) }) then return end
        seen = now
      end
    end, { ping = 15 })
  end)
  app:get("/*", function(c)
    local path = c:param("*") or ""
    if path == "" or path:sub(-1) == "/" then path = path .. "index.html" end
    local text = state.files[path]
    if not text and state.copies[path] then text = fs.read(state.copies[path]) end
    if not text and state.err and (path:match("%.html$") or not path:find(".", 1, true)) then
      -- No site yet (the first build failed): the error, on a page that
      -- reloads when a build works.
      c:set_header("Content-Type", "text/html; charset=utf-8")
      c:set_header("Cache-Control", "no-store")
      return c:status(503):send(serve.page("<!doctype html>\n<html><body>\n</body></html>\n", state.err))
    end
    if not text then return c:status(404):text(t("the site has no page at {path}", { path = path })) end
    local kind = mime.type(path) or "application/octet-stream"
    if kind == "text/html" then text = serve.page(text, state.err) end
    c:set_header("Content-Type", kind:match("^text/") and kind .. "; charset=utf-8" or kind)
    c:set_header("Cache-Control", "no-store")
    return c:send(text)
  end)

  -- The watcher: a batch of changes, a short wait for the rest of them,
  -- then one rebuild.
  async.spawn(function()
    local watcher = assert(fs.watch())
    for _, w in ipairs(opts.watch) do watcher:add(w.path, { recursive = w.recursive }) end
    while true do
      local events = watcher:wait()
      if events and #events > 0 then
        watcher:wait(0.1)
        announce(build())
      end
    end
  end)

  return serve.listen(app, opts.port, function(port)
    opts.out:write(t("luna doc: serving the site at http://localhost:{port}/ (Ctrl-C stops it)", { port = port }), "\n")
    opts.out:flush()
  end)
end

return serve

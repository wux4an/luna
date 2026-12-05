-- Web applications: routes with handlers, middlewares, errors and a server to
-- listen with. Timeouts and limits are on by default, and the server shuts
-- down gracefully on INT and TERM.
--
-- [`app`] makes an application. A handler is a function `function(c)` that
-- returns a response; a middleware is a function `function(c, next)` (see
-- [`@std.http.middleware`]). An error is a value that the application
-- handles in one place. [`App:listen`] serves the application over the
-- network, and [`App:test`] runs a request through it without one.
--
-- # Examples
--
-- ```lua
-- local server = require("@std.http.server")
-- local app = server.app()
-- app:get("/hello/:name", function(c) return c:text("hello " .. c:param("name")) end)
-- app:test({method = "GET", path = "/hello/ana"}).body_text --> "hello ana"
-- ```
--
-- # Topics
--
-- ## Making an application
-- - [`app`]
-- - [`hosts`]
-- - [`serve`]
--
-- ## Running it
-- - [`App:listen`]
-- - [`App:shutdown`]
-- - [`App:test`]

-- Developer note: the parts are in src/std/http/internal/ (router, context,
-- serve), and the specification is internals/specs/std-http.md ("Server").

local async = require("@std.async")
local http = require("@std.http")
local context = require("@std.http.internal.context")
local headers_module = require("@std.http.internal.headers")
local headers_first = headers_module.first
local headers_has = headers_module.has
local options = require("@std.http.internal.options")
local router = require("@std.http.internal.router")
local serve = require("@std.http.internal.serve")
local url = require("@std.url")

--- The table of the server module: [`app`] makes an application, and [`hosts`]
--- and [`serve`] serve several host names.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:get("/", function(c) return c:text("ok") end)
--- app:test({method = "GET", path = "/"}).body_text --> "ok"
--- ```
---@class std.http.server_module
local M = {}

local bad = options.bad
local METHODS = { "GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS" }

-- The methods an application with no `methods` option accepts: the
-- registry's, TRACE left out (decision 43).
local STANDARD = {
  GET = true,
  HEAD = true,
  POST = true,
  PUT = true,
  DELETE = true,
  CONNECT = true,
  OPTIONS = true,
  PATCH = true,
}

-- Whether `app` takes `method`: its `methods` option, else the standard
-- ones and any other that a route of the application (or of one mounted
-- under it) was added for.
local function accepts_method(app, method)
  if app.accepts then return app.accepts[method] == true end
  if STANDARD[method] or app.extra[method] then return true end
  for _, m in ipairs(app.mounts) do
    if accepts_method(m.app, method) then return true end
  end
  return false
end

-- The Server header of an application that was asked to send it.
local function stamp(app, res)
  local value = app.server_value
  if value and not headers_has(res.headers, "server") then res.headers:set("Server", value) end
  return res
end

-- Dispatch ----------------------------------------------------------------------------

-- The error as raised: inside tasks, pcall is the runtime's Lua wrapper
-- (yields pass through it), whose handler runs after the stack unwound, so
-- a traceback here would show the wrapper, not the handler; the message
-- already says where (file:line).
local function traceback(err)
  return err
end

local function log_bug(app, c, err)
  local where = c._route and (c._route.method .. " " .. c._route.path) or (c:method() .. " " .. c:path())
  io.stderr:write(("http: %s failed: %s\n"):format(where, tostring(err)))
end

-- The response for an error: the application's on_error, or the default.
local function answer_error(app, c, err)
  if not http.error.is(err) then
    log_bug(app, c, err)
    err = http.error.internal_server_error(nil, nil, { cause = err })
  end
  if app.error_handler then
    local ok, res = xpcall(function() return app.error_handler(c, err) end, traceback)
    if ok and context.is_response(res) then
      res.error = res.error or err
      return res
    end
    log_bug(app, c, ok and "on_error returned no response" or res)
    err = http.error.internal_server_error()
  end
  return context.error_response(c, err)
end

-- Calls `fn(c, next)`: always a response (errors answered here).
local function invoke(app, c, fn, nxt)
  local ok, result = pcall(fn, c, nxt)
  if not ok then
    -- A cancellation (a timeout around the handler, a shutdown) is not
    -- the handler's error: it goes on to whoever cancelled.
    if async.is_cancelled(result) then error(result, 0) end
    return answer_error(app, c, result)
  end
  if context.is_response(result) then return result end
  if http.error.is(result) then return answer_error(app, c, result) end
  if result == nil then
    return answer_error(app, c, "the handler returned no response (a missing return?)")
  end
  return answer_error(app, c, ("the handler returned a %s, not a response"):format(type(result)))
end

-- Runs `list[i..]` then `final(c)`, each with a `next` for the rest.
local function chain(app, c, list, i, final)
  local fn = list[i]
  if not fn then return invoke(app, c, final, nil) end
  return invoke(app, c, fn, function() return chain(app, c, list, i + 1, final) end)
end

-- A path's segments as the router compares them: percent-decoded, and
-- lower case unless the app is case-sensitive. Prefixes of `use` and
-- `mount` are compared this way too, so "/API" or "/%61pi" cannot get past
-- a middleware added under "/api" while the router serves them (review).
local function canonical(app, path)
  local list = {}
  for raw in path:gmatch("[^/]+") do
    local seg = url.decode(raw)
    if not app.opts.case_sensitive then seg = seg:lower() end
    list[#list + 1] = seg
  end
  return list
end

-- The request's canonical segments are under `prefix` (whole segments).
local function under(segs, prefix)
  if #prefix > #segs then return false end
  for i = 1, #prefix do
    if segs[i] ~= prefix[i] then return false end
  end
  return true
end
M._canonical = canonical

local route_and_run

-- The middlewares added with `use` that apply to the request.
local NONE = {}

local function uses_of(app, c)
  if #app.uses == 0 then return NONE end
  local uses = {}
  local segs
  for _, use in ipairs(app.uses) do
    if not use.prefix then
      uses[#uses + 1] = use.fn
    else
      segs = segs or canonical(app, c:path())
      if under(segs, use.segs) then uses[#uses + 1] = use.fn end
    end
  end
  return uses
end

-- A mounted app under `prefix` answers its requests: its path as the app
-- sees it, its middlewares, its errors; the parent's `use` middlewares run
-- first (review: they did not, and an auth middleware was skipped).
local function mounted(app, c)
  if #app.mounts == 0 then return app, false end
  local segs = canonical(app, c:path())
  for _, m in ipairs(app.mounts) do
    if under(segs, m.segs) then
      local raw = {}
      for seg in c:path():gmatch("[^/]+") do raw[#raw + 1] = seg end
      local rest = table.concat(raw, "/", #m.segs + 1)
      return m.app, true, "/" .. rest .. ((c:path():sub(-1) == "/" and rest ~= "") and "/" or "")
    end
  end
  return app, false
end

function route_and_run(app, c)
  local sub, moved, sub_path = mounted(app, c)
  if moved then
    local function enter(cc)
      cc._path, cc.app = sub_path, sub
      if #sub.pres == 0 then return invoke(sub, cc, function(x) return route_and_run(sub, x) end) end
      return chain(sub, cc, sub.pres, 1, function(x) return route_and_run(sub, x) end)
    end
    local parent_uses = uses_of(app, c)
    if #parent_uses == 0 then return enter(c) end
    return chain(app, c, parent_uses, 1, enter)
  end
  local request = c.request
  local route, params, domain = app.router:match(request.method, c:path(), headers_first(request.headers, "host"))
  local uses = uses_of(app, c)
  local final
  if route then
    c._params, c._route, c._domain = params, route, domain
    local handlers = route.handlers
    if #handlers == 1 and #uses == 0 then
      -- The common case: one handler, no middleware; the caller's
      -- protected call covers it.
      return handlers[1](c)
    end
    final = function()
      return chain(app, c, handlers, 1, function() return nil end)
    end
    if #handlers == 1 then final = handlers[1] end
  elseif params then -- the path exists with other methods
    local allowed = params
    if request.method == "OPTIONS" then
      final = function(cc) return cc:set_header("Allow", table.concat(allowed, ", ")):empty() end
    else
      final = function() return http.error.method_not_allowed(nil, nil, { allow = allowed }) end
    end
  else
    final = app.not_found_handler or function() return http.error.not_found() end
  end
  return chain(app, c, uses, 1, final)
end

local function dispatch(app, request, info)
  if request.path == nil then
    local path = context.normalize(request.target)
    if not path then
      local c = context.new(app, request, info)
      return stamp(app, context.error_response(c, http.error.bad_request("a malformed path"))), true
    end
    request.path = path
  end
  if app.hosts then
    -- Virtual hosts: the app of the request's host.
    local host = (request.headers.host or ""):lower():gsub(":%d*$", ""):gsub("%.$", "")
    local target = app.hosts.exact[host]
    if not target then
      for _, w in ipairs(app.hosts.wild) do
        if #host > #w.suffix and host:sub(- #w.suffix) == w.suffix then
          target = w.app
          break
        end
      end
    end
    target = target or app.hosts.default
    if not target then
      local c = context.new(app, request, info)
      return stamp(app, context.error_response(c, http.error.misdirected_request()))
    end
    return dispatch(target, request, info)
  end
  local c = context.new(app, request, info)
  if not accepts_method(app, request.method) then
    -- Before any middleware: a method the application does not take is
    -- not its business (RFC 9110 §15.6.2).
    return stamp(app, context.error_response(c, http.error.not_implemented()))
  end
  local res
  local root = app._root
  if not root then
    root = function(cc) return route_and_run(app, cc) end
    app._root = root
  end
  local function run()
    if #app.pres == 0 then return invoke(app, c, root) end
    return chain(app, c, app.pres, 1, root)
  end
  local limit = info.settings and info.settings.timeouts.handler
  if limit then
    local _, _, code
    res, _, code = async.timeout(limit, run)
    if code == "timeout" then
      res = context.error_response(c, http.error.service_unavailable("the request took too long"))
    end
  else
    res = run()
  end
  if #c._cleanup > 0 then res.cleanup = c._cleanup end
  if res.drop then
    if res.cleanup then for _, fn in ipairs(res.cleanup) do pcall(fn) end end
    return nil
  end
  return stamp(app, res), res.close
end

local function run_hooks(app, event, ...)
  for _, hook in ipairs(app.hooks[event] or {}) do
    local ok, err = pcall(hook, ...)
    if not ok then io.stderr:write(("http: the %q hook failed: %s\n"):format(event, tostring(err))) end
  end
end

-- Applications ------------------------------------------------------------------------

--- A web application: its routes, middlewares and error handling, and the
--- `state` that its requests share.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:test({method = "GET", path = "/missing"}).status --> 404
--- ```
---@class std.http.app
---@field state table shared by every request of this application
---@field package router std.http.router
---@field package uses table[]
---@field package pres function[]
---@field package mounts table[] mounted applications, the longest prefix first
---@field package hooks table<string, function[]>
---@field package error_handler function?
---@field package not_found_handler function?
---@field package opts table
---@field package accepts table<string, boolean>? the `methods` option as a set
---@field package extra table<string, boolean> the methods, beyond the standard ones, that routes were added for
---@field package server_value string? what the `Server` header says, when it is sent
local App = {}
App.__index = App

--- The context of a request: what a handler receives as `c`.
---
--- A new one is made for every request and it stays valid after the handler
--- returns. Everything a handler needs is a method of it: the path's
--- parameters, the query, the headers, the cookies and the body to read, and
--- the builders of the response to return. **Use the methods**: the fields
--- that start with `_` (`c._params`, `c._route`…) belong to the server, they
--- change without notice and they are not API. Only `app` and `locals` are
--- fields.
---
--- A value is read the way it is written in the route: `/users/:id` makes
--- `c:param("id")`, `?page=2` makes `c:query("page")`. The typed readers
--- (`param_int`, `query_int`…) raise a 400 error when a value is malformed,
--- and the application answers it.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:get("/users/:id", function(c)
---   return c:json({ id = c:param_int("id"), page = c:query_int("page", 1) })
--- end)
--- app:test({method = "GET", path = "/users/7?page=2"}):json().page --> 2
--- ```
---
--- What a handler keeps for the next ones, in `c.locals`:
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:use(function(c, next) c.locals.user = "ana" return next() end)
--- app:get("/", function(c) return c:text(c.locals.user) end)
--- app:test({method = "GET", path = "/"}).body_text --> "ana"
--- ```
---@class std.http.context
---@field app std.http.app the application, with its `state`
---@field locals table this request's data for the next handlers
---@diagnostic disable-next-line: unused-local
local Context = {} -- its methods are made in @std.http.internal.context

---A route, as `app:get` returns it.
---@class std.http.route
---@field package route table the router's entry
---@field package app std.http.app
local Route = {}
Route.__index = Route

--- Names the route, so that [`App:url_for`] can build its path from the name.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/users/:id", function(c) return c:text("user") end):name("user")
--- app:url_for("user", {id = 7}) --> "/users/7"
--- ```
---@param name string the name, unique in the application
---@return std.http.route route the same route, for chaining
function Route:name(name)
  if type(name) ~= "string" or name == "" then bad("name", "a name expected") end
  self.route.name = name
  self.app.router:named(self.route)
  return self
end

local function check_handlers(func, ...)
  local handlers = { ... }
  if #handlers == 0 then bad(func, "a handler expected", 2) end
  for i = 1, select("#", ...) do
    if type(handlers[i]) ~= "function" then
      bad(func, ("handler %d: a function expected, got %s"):format(i, type(handlers[i])), 2)
    end
  end
  return handlers
end

local function add(self, methods, path, handlers, func, prefix, before, domain)
  local full = (prefix or "") .. path
  if prefix and path == "/" then full = prefix end
  local list = {}
  for _, h in ipairs(before or {}) do list[#list + 1] = h end
  -- Route middlewares wrap the handler: every function but the last is
  -- function(c, next).
  for _, h in ipairs(handlers) do list[#list + 1] = h end
  local last = list[#list]
  list[#list] = function(c) return last(c) end
  local route
  for _, method in ipairs(methods) do
    if method ~= "ALL" and not STANDARD[method] then self.extra[method] = true end
    local ok, result = pcall(self.router.add, self.router, method, full, list, domain)
    if not ok then error((tostring(result):gsub("^[^:]*:%d+: ", "")), 3) end
    route = result
    for _, hook in ipairs(self.hooks.route or {}) do hook({ method = method, path = full }) end
  end
  return setmetatable({ route = route, app = self }, Route)
end

local function method_adder(method)
  return function(self, path, ...)
    return add(self, { method }, path, check_handlers(method:lower(), ...), method:lower())
  end
end

--- Adds a route for `GET`, which answers `HEAD` too.
---
--- The arguments are the path, then any middlewares, then the handler. A path
--- can hold parameters such as `:id`, and `<int>` after one accepts whole
--- numbers only.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:get("/users/:id<int>", function(c) return c:text("user " .. c:param_int("id")) end)
--- app:test({method = "GET", path = "/users/7"}).body_text --> "user 7"
--- ```
---@type fun(self: std.http.app, path: string, ...: function): std.http.route
App.get = method_adder("GET")
--- Adds a route for `POST`.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:post("/users", function(c) return c:status(201):json({id = 1}) end)
--- app:test({method = "POST", path = "/users"}).status --> 201
--- ```
---@type fun(self: std.http.app, path: string, ...: function): std.http.route
App.post = method_adder("POST")
--- Adds a route for `PUT`.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:put("/users/:id<int>", function(c) return c:text("updated") end)
--- app:test({method = "PUT", path = "/users/1"}).body_text --> "updated"
--- ```
---@type fun(self: std.http.app, path: string, ...: function): std.http.route
App.put = method_adder("PUT")
--- Adds a route for `PATCH`.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:patch("/users/:id<int>", function(c) return c:text("patched") end)
--- app:test({method = "PATCH", path = "/users/1"}).body_text --> "patched"
--- ```
---@type fun(self: std.http.app, path: string, ...: function): std.http.route
App.patch = method_adder("PATCH")
--- Adds a route for `DELETE`.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:delete("/users/:id<int>", function(c) return c:status(204):text("") end)
--- app:test({method = "DELETE", path = "/users/1"}).status --> 204
--- ```
---@type fun(self: std.http.app, path: string, ...: function): std.http.route
App.delete = method_adder("DELETE")
--- Adds a route for `HEAD` only: a `GET` route answers `HEAD` too.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:head("/ping", function(c) return c:status(200):text("") end)
--- app:test({method = "HEAD", path = "/ping"}).status --> 200
--- ```
---@type fun(self: std.http.app, path: string, ...: function): std.http.route
App.head = method_adder("HEAD")
--- Adds a route for `OPTIONS`, such as a CORS preflight.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:options("/users", function(c) return c:status(204):text("") end)
--- app:test({method = "OPTIONS", path = "/users"}).status --> 204
--- ```
---@type fun(self: std.http.app, path: string, ...: function): std.http.route
App.options = method_adder("OPTIONS")

--- Adds a route for every method.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:all("/ping", function(c) return c:text("pong") end)
--- app:test({method = "DELETE", path = "/ping"}).body_text --> "pong"
--- ```
---@param path string the path, such as `/ping`
---@return std.http.route route the route, for [`Route:name`]
function App:all(path, ...)
  return add(self, { "ALL" }, path, check_handlers("all", ...), "all")
end

--- Adds a route for some methods.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:add({"GET", "POST"}, "/items", function(c) return c:text("items") end)
--- app:test({method = "POST", path = "/items"}).body_text --> "items"
--- ```
---
--- # Raises
---
--- Raises if `methods` is not a list of upper-case method names.
---@param methods string[] the methods, such as `{"GET", "POST"}`
---@param path string the path
---@return std.http.route route the route, for [`Route:name`]
function App:add(methods, path, ...)
  if type(methods) ~= "table" or #methods == 0 then bad("add", "a list of methods expected") end
  for _, m in ipairs(methods) do
    if type(m) ~= "string" or not m:match("^%u+$") then
      bad("add",
        ("method %q: an upper-case token expected"):format(tostring(m)))
    end
  end
  return add(self, methods, path, check_handlers("add", ...), "add")
end

--- Returns a route on one path, to add methods to by chaining.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- local http = require("@std.http")
--- app:route("/events")
---   :get(function(c) return c:text("list") end)
---   :post(function(c) return c:status(http.status.created):json({}) end)
--- app:test({method = "POST", path = "/events"}).status --> 201
--- ```
---@param path string the path that the chained methods share
function App:route(path)
  local app = self
  local chainer = {}
  for _, method in ipairs(METHODS) do
    chainer[method:lower()] = function(ch, ...)
      add(app, { method }, path, check_handlers(method:lower(), ...), method:lower())
      return ch
    end
  end
  function chainer.all(ch, ...)
    add(app, { "ALL" }, path, check_handlers("all", ...), "all")
    return ch
  end

  return chainer
end

--- Adds a middleware for every request, or for the requests under a prefix.
---
--- A middleware is a function `function(c, next)`. Without a prefix it runs for
--- every request. With one, such as `/api`, it runs for the paths under it.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:use("/api", function(c, next) return c:status(403):text("closed") end)
--- app:test({method = "GET", path = "/api/items"}).status --> 403
--- ```
---@param prefix? string a path prefix that starts with `/`; every request when nil
---@param ... function the middlewares, in order
---@return std.http.app app the application, for chaining
function App:use(prefix, ...)
  local fns = { ... }
  if type(prefix) == "function" then
    table.insert(fns, 1, prefix)
    prefix = nil
  elseif type(prefix) ~= "string" or prefix:sub(1, 1) ~= "/" then
    bad("use", "a path prefix or a middleware expected")
  end
  if #fns == 0 then bad("use", "a middleware expected") end
  for _, fn in ipairs(fns) do
    if type(fn) ~= "function" then bad("use", "middlewares are functions(c, next)") end
    local clean = prefix and prefix:gsub("/$", "") or nil
    if clean == "" then clean = nil end
    local segs = clean and canonical(self, clean)
    local run = fn
    if clean then
      -- The middleware knows the prefix it was added under (mw.static
      -- serves paths below it).
      run = function(c, nxt)
        c._prefix = clean
        return fn(c, nxt)
      end
    end
    self.uses[#self.uses + 1] = { prefix = clean, segs = segs, fn = run }
  end
  return self
end

--- Adds a middleware that runs before the router, for every request.
---
--- It runs even for a request that no route matches, and it may answer the
--- request itself.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:pre(function(c, next) return c:status(503):text("down") end)
--- app:test({method = "GET", path = "/anything"}).status --> 503
--- ```
---@param ... function the middlewares, in order
---@return std.http.app app the application, for chaining
function App:pre(...)
  for _, fn in ipairs({ ... }) do
    if type(fn) ~= "function" then bad("pre", "middlewares are functions(c, next)") end
    self.pres[#self.pres + 1] = fn
  end
  return self
end

--- Sets the handler of the requests that no route matches. The default answers 404.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:not_found(function(c) return c:status(404):text("no such page") end)
--- app:test({method = "GET", path = "/nowhere"}).body_text --> "no such page"
--- ```
---@param fn fun(c: std.http.context): std.http.response_value the handler
---@return std.http.app app the application, for chaining
function App:not_found(fn)
  if type(fn) ~= "function" then bad("not_found", "a handler expected") end
  self.not_found_handler = fn
  return self
end

--- Sets the function that turns errors into responses.
---
--- It is called as `fn(c, err)`, where `err` is an HTTP error. A bug in a
--- handler becomes a 500 error, and its cause is logged.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- local http = require("@std.http")
--- app:on_error(function(c, err) return c:status(err.status):text(err.message) end)
--- app:get("/fail", function(c) return http.error.bad_request("no good") end)
--- app:test({method = "GET", path = "/fail"}).body_text --> "no good"
--- ```
---@param fn fun(c: std.http.context, err: std.http.error_value): std.http.response_value the function that answers an error
---@return std.http.app app the application, for chaining
function App:on_error(fn)
  if type(fn) ~= "function" then bad("on_error", "a function expected") end
  self.error_handler = fn
  return self
end

local EVENTS = { route = true, listen = true, shutdown = true, pre_shutdown = true, worker = true, mount = true }

--- Runs `fn` when an event happens: `"route"` when a route is added, `"listen"`,
--- `"pre_shutdown"`, `"shutdown"`, `"worker"` and `"mount"`.
---
--- # Examples
---
--- ```lua no-run
--- local app = require("@std.http.server").app()
--- app:on("shutdown", function() print("bye") end)
--- ```
---
--- # Raises
---
--- Raises if `event` is not one of the names above.
---@param event "route"|"listen"|"pre_shutdown"|"shutdown"|"worker"|"mount" the event to hook
---@param fn function the function to run
---@return std.http.app app the application, for chaining
function App:on(event, fn)
  if not EVENTS[event] then bad("on", ("unknown event %q"):format(tostring(event))) end
  if type(fn) ~= "function" then bad("on", "a function expected") end
  local list = self.hooks[event] or {}
  self.hooks[event] = list
  list[#list + 1] = fn
  return self
end

--- Adds a route constraint, which a path parameter uses as in `:n<even>`.
---
--- The function `fn(value, arg)` is true when the parameter's value holds the
--- constraint. `arg` is the argument given in the path, if any. A path whose
--- value fails the constraint matches no route.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:constraint("even", function(value) return tonumber(value) % 2 == 0 end)
--- app:get("/n/:v<even>", function(c) return c:text("even") end)
--- app:test({method = "GET", path = "/n/4"}).body_text --> "even"
--- app:test({method = "GET", path = "/n/3"}).status --> 404
--- ```
---@param name string the constraint's name: a letter or an underscore, then word characters
---@param fn fun(value: string, arg?: string): boolean whether the value holds the constraint
---@return std.http.app app the application, for chaining
function App:constraint(name, fn)
  if type(name) ~= "string" or not name:match("^[%a_][%w_]*$") then bad("constraint", "a name expected") end
  if type(fn) ~= "function" then bad("constraint", "a function expected") end
  self.router:constraint(name, fn)
  return self
end

---The options of [`url_for`].
---@class std.http.server.url_for_options
---@field query? table the query fields added to the path; default nil: none

--- Returns the path of the route with a name, with its parameters filled in.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:get("/users/:id", function(c) return c:text("user") end):name("user")
--- app:url_for("user", {id = 7}) --> "/users/7"
--- app:url_for("user", {id = 7}, {query = {tab = "posts"}}) --> "/users/7?tab=posts"
--- ```
---@param name string the name of the route, from [`Route:name`]
---@param params? table the path parameters, by name
---@param opts? std.http.server.url_for_options the query string to add to the path
---@return string path the path, with its query
function App:url_for(name, params, opts)
  return self.router:url_for(name, params, opts)
end

--- Returns every route as `{method, path, name}`, in the order they were added.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:get("/a", function(c) return c:text("a") end)
--- app:post("/b", function(c) return c:text("b") end)
--- #app:routes() --> 2
--- app:routes()[2].path --> "/b"
--- ```
---@return {method: string, path: string, name: string?}[] routes the routes
function App:routes()
  local list = {}
  for _, r in ipairs(self.router:routes()) do list[#list + 1] = { method = r.method, path = r.path, name = r.name } end
  return list
end

--- Removes the routes on a path: those of one method, or every one of them.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:get("/a", function(c) return c:text("a") end)
--- app:remove_route("/a", "GET")
--- app:test({method = "GET", path = "/a"}).status --> 404
--- ```
---@param path string the path of the routes
---@param method? string the method to remove, such as `"GET"`; every method when nil
---@return std.http.app app the application, for chaining
function App:remove_route(path, method)
  self.router:remove(path, method)
  return self
end

local function group_of(app, prefix, before, domain)
  local g = {}
  for _, method in ipairs(METHODS) do
    g[method:lower()] = function(_, path, ...)
      return add(app, { method }, path, check_handlers(method:lower(), ...), method:lower(), prefix, before, domain)
    end
  end
  function g.all(_, path, ...)
    return add(app, { "ALL" }, path, check_handlers("all", ...), "all", prefix, before, domain)
  end

  function g.add(_, methods, path, ...)
    return add(app, methods, path, check_handlers("add", ...), "add", prefix, before, domain)
  end

  function g.group(_, sub, ...)
    local more = {}
    for _, h in ipairs(before) do more[#more + 1] = h end
    for _, h in ipairs({ ... }) do
      if type(h) ~= "function" then bad("group", "middlewares are functions(c, next)") end
      more[#more + 1] = h
    end
    return group_of(app, (prefix or "") .. sub:gsub("/$", ""), more, domain)
  end

  function g.use(_, ...)
    for _, h in ipairs({ ... }) do before[#before + 1] = h end
    return g
  end

  return g
end

--- Returns a router under a prefix, whose routes run the given middlewares first.
---
--- The routes that are added to the router are the application's routes, with
--- the prefix in their paths.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- local api = app:group("/api", function(c, next) return next() end)
--- api:get("/items", function(c) return c:text("items") end)
--- app:test({method = "GET", path = "/api/items"}).body_text --> "items"
--- ```
---@param prefix string the path prefix, such as `/api`
---@param ... function the middlewares, which run before each route of the group
function App:group(prefix, ...)
  if type(prefix) ~= "string" or prefix:sub(1, 1) ~= "/" then bad("group", "a path prefix expected") end
  prefix = prefix:gsub("/$", "")
  local before = {}
  for _, h in ipairs({ ... }) do
    if type(h) ~= "function" then bad("group", "middlewares are functions(c, next)") end
    before[#before + 1] = h
  end
  return group_of(self, prefix, before)
end

--- Serves another application under a prefix: its routes, with their paths
--- inside the prefix, its middlewares and its errors.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local admin = server.app()
--- admin:get("/stats", function(c) return c:text("stats") end)
--- local app = server.app()
--- app:mount("/admin", admin)
--- app:test({method = "GET", path = "/admin/stats"}).body_text --> "stats"
--- ```
---@param prefix string the path prefix, such as `/admin`
---@param other std.http.app the application to serve under the prefix
function App:mount(prefix, other)
  if type(prefix) ~= "string" or prefix:sub(1, 1) ~= "/" then bad("mount", "a path prefix expected") end
  if getmetatable(other) ~= App or other == self then bad("mount", "another application expected") end
  prefix = prefix:gsub("/$", "")
  self.mounts[#self.mounts + 1] = { prefix = prefix, segs = canonical(self, prefix), app = other }
  table.sort(self.mounts, function(a, b) return #a.segs > #b.segs end)
  run_hooks(other, "mount", self)
  return self
end

---The options of [`websocket`].
---@class std.http.server.websocket_options
---@field protocols? string[] the subprotocols, in the server's order; default nil: none
---@field origins? string[]|"*"|function the origins allowed: a list, `"*"`, or a function that tells; default nil: this server's own origin
---@field compress? boolean accepts permessage-deflate when the client offers it; default nil: off
---@field max? integer|string the bytes of one message; default: the app's `limits.websocket_message_bytes`, 1 MiB
---@field ping? number|false seconds between pings; a peer silent for two pings is gone; `false` turns pings off; default 30

--- Adds a WebSocket endpoint: `handler(ws)` runs once the handshake is done,
--- after the route's middlewares.
---
--- The options are `protocols` (the subprotocols, in the server's order),
--- `origins` (a list, `"*"`, or a function; by default only this server's own
--- origin, against cross-site WebSocket hijacking), `compress`
--- (permessage-deflate), `max` (the bytes of a message, as listen's
--- `limits.websocket_message_bytes`) and `ping` (seconds, 30 by default: a peer
--- silent for two pings is gone).
---
--- # Examples
---
--- ```lua no-run
--- local app = require("@std.http.server").app()
--- app:websocket("/chat", function(ws)
---   local message = ws:receive()
---   while message do
---     ws:send("echo: " .. message)
---     message = ws:receive()
---   end
--- end)
--- ```
---@param path string the path of the endpoint
---@param handler fun(ws: std.http.websocket) the function that talks over the connection
---@param opts? std.http.server.websocket_options the handshake's options
---@return std.http.route route the route, for [`Route:name`]
function App:websocket(path, handler, opts)
  if type(handler) ~= "function" then bad("websocket", "a handler expected") end
  opts = options.check(opts, { protocols = true, origins = true, compress = true, max = true, ping = true }, "websocket")
  local ws = require("@std.http.internal.ws")
  local max = opts.max and options.size(opts.max, "max", "websocket")
  return add(self, { "GET" }, path, { function(c)
    local settings = c._info.settings
    local conn, err, message, code = ws.upgrade(c, {
      protocols = opts.protocols,
      origins = opts.origins,
      compress = opts.compress,
      max = max or (settings and settings.limits.websocket_message_bytes),
      ping = opts.ping == nil and 30 or opts.ping or nil,
      write_timeout = settings and settings.timeouts.write,
    })
    if not conn then
      if err then return err end
      return c:drop()
    end
    local ok, failure = pcall(handler, conn)
    if not conn.closed then
      if ok then conn:close(1000) else conn:close(1011, "server error") end
    end
    if not ok then
      if async.is_cancelled(failure) then error(failure, 0) end
      io.stderr:write("http: websocket ", path, " failed: ", tostring(failure), "\n")
    end
    -- The connection was the WebSocket's: nothing more is written.
    return c:drop()
  end }, "websocket")
end

--- Returns a router for the hosts that match a pattern, such as
--- `":tenant.example.com"`: its routes match only those hosts.
---
--- A handler reads the part that the pattern names with `c:domain_param(name)`.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:domain(":tenant.example.com"):get("/", function(c) return c:text(c:domain_param("tenant")) end)
--- app:test({method = "GET", path = "/", headers = {Host = "ana.example.com"}}).body_text --> "ana"
--- ```
---@param pattern string the host pattern, whose `:name` parts are read by `domain_param`
function App:domain(pattern)
  local ok, domain = pcall(self.router.domain, self.router, pattern)
  if not ok then bad("domain", (tostring(domain):gsub("^[^:]*:%d+: ", ""))) end
  return group_of(self, nil, {}, domain)
end

-- Listening ---------------------------------------------------------------------------

local LISTEN = {
  tls = true,
  http2 = true,
  workers = true,
  timeouts = true,
  limits = true,
  max_connections = true,
  proxy = true,
  keepalive = true,
  shutdown_timeout = true,
  reload_signal = true,
  banner = true,
  backlog = true,
}
local TIMEOUTS = { header = true, read = true, write = true, idle = true, handler = true }
local LIMITS = {
  header_bytes = true,
  header_count = true,
  url_bytes = true,
  body_bytes = true,
  multipart_files = true,
  multipart_file_bytes = true,
  websocket_message_bytes = true,
}

-- Whom to believe about the client's address (listen's `proxy`): the
-- trusted networks and the header they set.
local function proxy_trust(given)
  if given == nil then return nil end
  options.check(given, { trusted = true, header = true }, "listen (proxy)", 3)
  local net = require("@std.net")
  local trusted = {}
  for _, item in ipairs(given.trusted or {}) do
    local cidr = type(item) == "string" and (net.cidr(item) or (net.ip(item) and
      net.cidr(item .. (item:find(":", 1, true) and "/128" or "/32"))))
    if not cidr then bad("listen", ("proxy.trusted: an address or network expected, got %s"):format(tostring(item)), 3) end
    trusted[#trusted + 1] = cidr
  end
  local header = given.header or "X-Forwarded-For"
  if header ~= "X-Forwarded-For" and header ~= "X-Real-IP" then
    bad("listen", "proxy.header: \"X-Forwarded-For\" or \"X-Real-IP\" expected", 3)
  end
  return { trusted = trusted, header = header:lower() }
end

local function listen_settings(app, opts)
  opts = options.check(opts, LISTEN, "listen", 2)
  local timeouts = { header = 10, read = 30, write = 30, idle = 60 }
  for key, value in pairs(options.check(opts.timeouts, TIMEOUTS, "listen (timeouts)", 2)) do
    timeouts[key] = options.seconds(value, "timeouts." .. key, "listen", 2)
  end
  local limits = {
    header_bytes = 65536,
    header_count = 100,
    url_bytes = 8192,
    body_bytes = app.body_limit,
    multipart_files = 16,
    multipart_file_bytes = 32 * 1024 * 1024,
    websocket_message_bytes = 1024 * 1024,
  }
  for key, value in pairs(options.check(opts.limits, LIMITS, "listen (limits)", 2)) do
    if key == "header_count" or key == "multipart_files" then
      if type(value) ~= "number" or value % 1 ~= 0 or value < 1 then
        bad("listen", ("limits.%s: a positive whole number expected"):format(key), 2)
      end
      limits[key] = value
    else
      limits[key] = options.size(value, "limits." .. key, "listen", 2)
    end
  end
  local max = opts.max_connections or 10000
  if type(max) ~= "number" or max % 1 ~= 0 or max < 1 then bad("listen", "max_connections: a positive number", 2) end
  local workers = opts.workers or 1
  if type(workers) ~= "number" or workers % 1 ~= 0 or workers < 0 then
    bad("listen", "workers: a whole number expected (0: one per processor)", 2)
  end
  if workers == 0 then workers = require("@std.env").cpus() end
  local reload = opts.reload_signal
  if reload == nil then reload = "HUP" end
  if reload ~= false and type(reload) ~= "string" then bad("listen", "reload_signal: a signal name or false", 2) end
  return {
    timeouts = timeouts,
    limits = limits,
    max_connections = max,
    keepalive = opts.keepalive ~= false,
    workers = workers,
    reload_signal = reload or nil,
    http2 = opts.http2 ~= false,
    h2c = opts.http2 == "h2c" and not opts.tls,
    shutdown_timeout = opts.shutdown_timeout and options.seconds(opts.shutdown_timeout, "shutdown_timeout",
      "listen", 2) or 15,
    tls = opts.tls,
    banner = opts.banner ~= false,
    backlog = opts.backlog,
    proxy = proxy_trust(opts.proxy),
    active = 0,
    connections = {},
  }
end

local function banner(app, listeners, settings)
  local fs = require("@std.fs")
  if not settings.banner or not fs.stdout:is_terminal() then return end
  local lines = { ("%s listening on"):format(app.opts.name or "http") }
  for _, l in ipairs(listeners) do
    local a = l.address
    if a.unix then
      lines[#lines + 1] = "  unix:" .. a.unix
    else
      local _, port = l.server:address()
      lines[#lines + 1] = ("  %s://%s:%d"):format(settings.tls and "https" or "http",
        a.host == "*" and "localhost" or a.host, port)
    end
  end
  for _, r in ipairs(app:routes()) do
    lines[#lines + 1] = ("  %-7s %s%s"):format(r.method, r.path,
      r.name and "  (" .. r.name .. ")" or "")
  end
  io.stdout:write(table.concat(lines, "\n") .. "\n")
end

--- Serves the application over the network, until it is shut down.
---
--- It returns when the program receives INT or TERM, or when [`App:shutdown`]
--- is called. The address is `":8080"`, `"127.0.0.1:8080"`, `"[::1]:8080"`,
--- `8080`, `"unix:/run/app.sock"`, or a list of them. Loads [`@std.async`], and
--- can run in a task.
---
--- # Examples
---
--- ```lua no-run
--- local app = require("@std.http.server").app()
--- assert(app:listen(":8080", {timeouts = {idle = 30}}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the application cannot listen, such as
--- when the port is taken.
---@param addr string|integer|(string|integer)[] the address, or a list of addresses
---@param opts? table the server's settings: timeouts, limits, TLS and the rest
---@return true? done `true` when the application has stopped
---@return string? message why it failed
---@return string? code a stable code, see Errors
function App:listen(addr, opts)
  if self.serving then error("http: the application is already listening", 2) end
  local list = type(addr) == "table" and addr or { addr }
  local addresses = {}
  for _, a in ipairs(list) do
    local parsed = serve.parse_address(a)
    if not parsed then
      bad("listen",
        ("an address expected (\":8080\", \"host:port\", \"unix:/path\"), got %s"):format(tostring(a)))
    end
    addresses[#addresses + 1] = parsed
  end
  local settings = listen_settings(self, opts)
  if type(settings.tls) == "table" and settings.tls._acme and settings.workers ~= 1 then
    return nil, "http.listen: acme: one worker only (workers = 1): the CA's challenges reach one process", "invalid"
  end
  local workers = require("@std.http.internal.workers")
  local env = require("@std.env")
  local worker_id, worker_fds = workers.worker_id()
  local listeners, message, code
  if worker_id then
    -- A worker: the supervisor's sockets, from descriptor 3 on.
    if worker_fds ~= #addresses then
      return nil, ("http.listen: the supervisor passed %s sockets for %d addresses"):format(
        tostring(worker_fds), #addresses), "invalid"
    end
    listeners, message, code = serve.inherit(addresses, 3)
  elseif os.getenv("LISTEN_PID") == tostring(env.pid()) and tonumber(os.getenv("LISTEN_FDS") or "") == #addresses then
    -- systemd's socket activation: the sockets it opened, in order.
    listeners, message, code = serve.inherit(addresses, 3)
    env.unset("LISTEN_PID")
    env.unset("LISTEN_FDS")
    env.unset("LISTEN_FDNAMES")
  else
    listeners, message, code = serve.bind(addresses, settings)
  end
  if not listeners then return nil, ("http.listen: %s"):format(message), code end
  if settings.workers ~= 1 and not worker_id then
    -- The supervisor: it serves nothing itself.
    ---@private
    self.serving = settings
    settings.listeners = listeners
    local info = { addresses = {}, tls = settings.tls ~= nil, workers = settings.workers }
    for _, l in ipairs(listeners) do
      local host, port = l.server:address()
      info.addresses[#info.addresses + 1] = { host = host, port = port }
    end
    local ok = workers.supervise(settings, listeners, settings.workers, function()
      banner(self, listeners, settings)
      run_hooks(self, "listen", info)
    end)
    ---@private
    self.serving = nil
    run_hooks(self, "shutdown")
    return ok
  end
  listeners, message, code = serve.secure(listeners, settings)
  if not listeners then return nil, ("http.listen: %s"):format(message), code end
  if worker_id then run_hooks(self, "worker", { id = worker_id }) end
  ---@private
  self.serving = settings
  settings.listeners = listeners
  settings.done = async.event()
  local app = self
  local function handle(conn, l)
    local host, port = conn:remote_address()
    local info = { remote = host, remote_port = port, secure = settings.tls ~= nil, listener = l }
    serve.connection(settings, conn, info, function(request, i) return dispatch(app, request, i) end)
  end
  local info = { addresses = {}, tls = settings.tls ~= nil }
  for _, l in ipairs(listeners) do
    local host, port = l.server:address()
    info.addresses[#info.addresses + 1] = { host = host, port = port }
  end
  settings.sweeper = serve.sweep(settings)
  settings.accepting = serve.accept_loop(settings, listeners, handle)
  for _, name in ipairs({ "INT", "TERM" }) do
    settings[name] = async.spawn({ detached = true }, function()
      async.signal(name)
      app:shutdown()
    end)
  end
  banner(self, listeners, settings)
  run_hooks(self, "listen", info)
  settings.done:wait()
  return true
end

--- Stops serving: no new connections are taken, and [`App:listen`] returns.
---
--- The running requests finish, for `timeout` seconds at most (`listen`'s
--- `shutdown_timeout` by default). The idle connections close.
---
--- # Examples
---
--- ```lua no-run
--- # local app ---@type std.http.app
--- app:shutdown(5)
--- ```
---@param timeout? number the seconds the running requests may take to finish
function App:shutdown(timeout)
  local settings = self.serving
  if settings and settings.stop_workers then
    -- The supervisor: stop the workers; its listen returns then.
    return settings.stop_workers()
  end
  if not settings or settings.closing then return end
  settings.closing = true
  run_hooks(self, "pre_shutdown")
  for _, l in ipairs(settings.listeners) do l.server:close() end
  for entry in pairs(settings.connections) do
    if entry.idle then entry.conn:close() end
  end
  if settings.active > 0 then
    settings.drained = async.event()
    async.timeout(timeout or settings.shutdown_timeout, function() settings.drained:wait() end)
    for entry in pairs(settings.connections) do entry.conn:close() end
  end
  for _, name in ipairs({ "INT", "TERM" }) do
    if settings[name] and not settings[name]:done() then settings[name]:cancel() end
  end
  ---@private
  self.serving = nil
  run_hooks(self, "shutdown")
  settings.done:set()
end

local APP = {
  name = true,
  server_header = true,
  strict_routing = true,
  case_sensitive = true,
  methods = true,
  body_limit = true,
  views = true,
  layout = true,
  helpers = true,
  stream_request_body = true,
}

---The options of [`app`].
---@class std.http.server.app_options
---@field name? string the name in the message that [`listen`] prints, and the value of the `Server` header when `server_header` is on; default nil: "http" in the message, "luna" in the header
---@field server_header? boolean makes every answer of the application carry `Server: <name>`, unless a handler set its own; default nil: false, no `Server` header
---@field strict_routing? boolean makes a trailing slash matter: `/users` and `/users/` differ; default nil: false
---@field case_sensitive? boolean makes paths match their letter case; default nil: false
---@field methods? string[] the methods the application accepts, upper case; a request with another method gets 501 before any middleware runs; default nil: GET, HEAD, POST, PUT, PATCH, DELETE, CONNECT and OPTIONS, `TRACE` refused, and any other method that a route was added for with [`App:add`]
---@field body_limit? integer|string the most bytes of a request body; default 4194304 (4 MiB)
---@field views? string|table the directory of the views, or an object with a `read(name)` method; default "views"
---@field layout? string the layout view that wraps each rendered view; default nil: none
---@field helpers? table functions and values that the views can use; default nil: none
---@field stream_request_body? boolean lets handlers read the body as it arrives with `c:body_reader()`, in pieces, instead of whole with `c:body()`; the body limit and the read timeouts still hold; default nil: false

--- Returns a new application.
---
--- The options set its behavior: its name, its routing (`strict_routing`,
--- `case_sensitive`), the accepted `methods`, whether it sends a `Server`
--- header (`server_header`), the `body_limit` (4 MiB by default),
--- `stream_request_body` and the rest.
---
--- The keys that a middleware needs, such as the one of `mw.flash`,
--- `mw.encrypt_cookie` or `mw.jwt`, are options of that middleware: the
--- application keeps no secret of its own.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app()
--- app:get("/", function(c) return c:text("hello, luna") end)
--- app:test({method = "GET", path = "/"}).body_text --> "hello, luna"
--- ```
---
--- An application can name itself in a `Server` header (off by default), take
--- only some methods (others get 501), and let its handlers stream the body of
--- a request (see `c:body_reader()`):
---
--- ```lua
--- local server = require("@std.http.server")
--- local app = server.app({
---   name = "notes",
---   server_header = true,
---   methods = {"GET", "HEAD", "OPTIONS", "POST"},
---   stream_request_body = true,
--- })
--- app:get("/", function(c) return c:text("ok") end)
--- app:test({method = "GET", path = "/"}).headers.server --> "notes"
--- app:test({method = "DELETE", path = "/"}).status --> 501
--- ```
---
--- ```lua no-run
--- local app = require("@std.http.server").app()
--- assert(app:listen(":8080"))
--- ```
---
--- # Raises
---
--- Raises on an option it does not know (`secret` is not one), or one of the
--- wrong kind.
---@param opts? std.http.server.app_options the application's options, such as `body_limit`
---@return std.http.app app the new application
function M.app(opts)
  opts = options.check(opts, APP, "server.app")
  for _, key in ipairs({ "server_header", "strict_routing", "case_sensitive", "stream_request_body" }) do
    if opts[key] ~= nil and type(opts[key]) ~= "boolean" then bad("server.app", ("%s: a boolean expected"):format(key)) end
  end
  if opts.name ~= nil and (type(opts.name) ~= "string" or opts.name == "" or opts.name:find("[%z\1-\31\127]")) then
    bad("server.app", "name: a text without control characters expected")
  end
  local accepts
  if opts.methods ~= nil then
    if type(opts.methods) ~= "table" or #opts.methods == 0 then
      bad("server.app", "methods: a list of upper-case method names expected")
    end
    accepts = {}
    for _, m in ipairs(opts.methods) do
      if type(m) ~= "string" or not m:match("^%u+$") then
        bad("server.app", ("methods: %q is not an upper-case method name"):format(tostring(m)))
      end
      accepts[m] = true
    end
  end
  local app = setmetatable({
    router = router.new({
      strict_routing = opts.strict_routing,
      case_sensitive = opts.case_sensitive,
    }),
    uses = {},
    pres = {},
    hooks = {},
    state = {},
    opts = opts,
    mounts = {},
    accepts = accepts,
    extra = {},
    server_value = opts.server_header and (opts.name or "luna") or nil,
    body_limit = opts.body_limit and options.size(opts.body_limit, "body_limit", "server.app")
      or 4 * 1024 * 1024,
  }, App)
  return app
end

--- Returns an application that answers each request with the application of its host.
---
--- The keys of `hosts` are exact names, `"*.example.com"` (any subdomain), or
--- `"*"` for the rest. Without `"*"`, a request for another host gets 421, the
--- misdirected request code. Listen with the application, or test it.
---
--- # Examples
---
--- ```lua
--- local server = require("@std.http.server")
--- local api, site = server.app(), server.app()
--- api:get("/", function(c) return c:text("api") end)
--- site:get("/", function(c) return c:text("site") end)
--- local both = server.hosts({["api.example.com"] = api, ["*"] = site})
--- both:test({method = "GET", path = "/", headers = {Host = "api.example.com"}}).body_text --> "api"
--- ```
---@param hosts table<string, std.http.app> the application of each host name
---@return std.http.app app the application that serves the hosts
function M.hosts(hosts)
  if type(hosts) ~= "table" then bad("hosts", "a table of host = app expected") end
  local dispatcher = M.app()
  local table_ = { exact = {}, wild = {} }
  for name, app in pairs(hosts) do
    if type(name) ~= "string" or getmetatable(app) ~= App then bad("hosts", "host names and apps expected") end
    name = name:lower()
    if name == "*" then
      table_.default = app
    elseif name:sub(1, 2) == "*." then
      table_.wild[#table_.wild + 1] = { suffix = name:sub(2), app = app }
    else
      table_.exact[name] = app
    end
  end
  table.sort(table_.wild, function(a, b) return #a.suffix > #b.suffix end)
  dispatcher.hosts = table_
  return dispatcher
end

--- Serves virtual hosts on an address, until the application is shut down.
---
--- It is [`hosts`] with [`App:listen`] in one call, and it returns like `listen`.
---
--- # Examples
---
--- ```lua no-run
--- # local api ---@type std.http.app
--- # local site ---@type std.http.app
--- assert(server.serve(":8080", {["api.example.com"] = api, ["*"] = site}))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the address cannot be listened on, as
--- [`App:listen`] reports it.
---@param addr string|integer|(string|integer)[] the address, or a list of addresses
---@param hosts table<string, std.http.app> the application of each host name
---@param opts? table the options of `listen`
---@return true? done `true` when the server has stopped
---@return string? message why it failed
---@return string? code a stable code, see Errors
function M.serve(addr, hosts, opts)
  return M.hosts(hosts):listen(addr, opts)
end

-- app:test --------------------------------------------------------------------------

---A response of `app:test`.
--- The response of [`App:test`]: the status, the headers and the body.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text("ok") end)
--- local res = app:test({method = "GET", path = "/"})
--- res.status --> 200
--- res.body_text --> "ok"
--- ```
---@class std.http.test_response
---@field status integer the status code
---@field headers std.http.headers the response headers
---@field body_text string the body, as text
local TestResponse = {}
TestResponse.__index = TestResponse

--- Returns the body, as bytes.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text("ok") end)
--- app:test({method = "GET", path = "/"}):body() --> "ok"
--- ```
---@return string body the body
function TestResponse:body() return self.body_text end

--- Returns the body as text.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text("ok") end)
--- app:test({method = "GET", path = "/"}):text() --> "ok"
--- ```
---@return string text the body, as text
function TestResponse:text() return self.body_text end

--- Returns the body decoded as JSON.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:json({ok = true}) end)
--- app:test({method = "GET", path = "/"}):json().ok --> true
--- ```
---
--- # Raises
---
--- Raises if the body is not JSON.
---@return any value the decoded body
function TestResponse:json()
  local value, message = require("@std.json").decode(self.body_text)
  if message then error("http: the response is not JSON: " .. message, 2) end
  return value
end

local TEST = { method = true, path = true, query = true, headers = true, body = true, json = true, form = true }

---The options of [`test`].
---@class std.http.server.test_options
---@field cookies? table a jar (@std.http.jar) kept across calls; default nil: none
---@field listen? table the settings of [`App:listen`] that the request uses, such as `limits` and `timeouts`; default nil: the defaults of [`App:listen`]

---Runs a request through the application without a network: the same
---parser, middlewares and writer as a connection. `request`: `method`
---("GET"), `path`, `query`, `headers`, and one of `body`, `json`, `form`.
---`opts.cookies`: a jar (@std.http.jar) kept across calls.
---
---```lua
---# local app, users = server.app(), {}
---# local test, http = require("@std.test"), require("@std.http")
---# app:post("/users", function(c) return c:status(http.status.created):json({}) end)
---local res = app:test({method = "POST", path = "/users", json = {name = "Ana"}})
---test.eq(res.status, http.status.created)
---```
---@param request table
---@param opts? std.http.server.test_options
---@return std.http.test_response
function App:test(request, opts)
  options.check(request, TEST, "test")
  opts = options.check(opts, { cookies = true, listen = true }, "test")
  local headers = require("@std.http.internal.headers")
  local h1 = require("@std.http.internal.h1")
  local url = require("@std.url")
  local json = require("@std.json")
  local method = request.method or "GET"
  local target = request.path or "/"
  if request.query then target = target .. (target:find("?", 1, true) and "&" or "?") .. url.query.encode(request.query) end
  local h = headers.new(request.headers)
  if not h.host then h:set("Host", "localhost") end
  local body = request.body
  if request.json ~= nil then
    body = json.encode(request.json)
    if not h["content-type"] then h:set("Content-Type", "application/json") end
  elseif request.form ~= nil then
    body = url.query.encode(request.form)
    if not h["content-type"] then h:set("Content-Type", "application/x-www-form-urlencoded") end
  end
  local origin = "http://" .. h.host .. target
  if opts.cookies and not h.cookie then
    local cookie = opts.cookies:header(origin)
    if cookie then h:set("Cookie", cookie) end
  end
  if body then h:set("Content-Length", #body) end
  local connection = h.connection
  if not connection or not connection:lower():find("close", 1, true) then
    h:set("Connection", connection and connection .. ", close" or "close")
  end
  local wire = h1.request_head(method, target, h) .. (body or "")
  local out = {}
  local given = false
  local conn = {
    read = function()
      if given then return nil end
      given = true
      return wire
    end,
    write = function(_, data)
      out[#out + 1] = data
      return true
    end,
    close = function() end,
    shutdown = function() end,
    remote_address = function() return "127.0.0.1", 1 end,
  }
  local settings = listen_settings(self, opts.listen)
  settings.max_connections = 1
  settings.active = 1
  local app = self
  serve.connection(settings, conn, { remote = "127.0.0.1", remote_port = 1, secure = false },
    function(req, i) return dispatch(app, req, i) end)
  local response_wire = table.concat(out)
  local reader = h1.reader({
    read = function()
      if response_wire == "" then return nil end
      local data = response_wire
      response_wire = ""
      return data
    end,
  }, "response", { head_bytes = 1024 * 1024, fields = 1000 })
  if method == "HEAD" then reader:skip_body() end
  local head
  repeat
    head = reader:head()
    if head and head.status < 200 then while reader:body() do end end
  until not head or head.status >= 200
  if not head then error("http: app:test: the application answered nothing (a dropped request?)", 2) end
  local pieces = {}
  while true do
    local piece = reader:body()
    if not piece then break end
    pieces[#pieces + 1] = piece
  end
  if opts.cookies then
    for _, value in ipairs(head.headers:all("set-cookie")) do opts.cookies:set(origin, value) end
  end
  return setmetatable({ status = head.status, headers = head.headers, body_text = table.concat(pieces) }, TestResponse)
end

return M

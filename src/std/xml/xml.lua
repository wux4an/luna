-- @std.xml: XML documents (internals/specs/std-xml.md). expat parses (the
-- native core src/std/xml/native.c, @std.xml.native, which never loads
-- external entities and limits entity expansion); this module builds
-- trees, runs streaming handlers, answers path queries and writes XML.
-- Every walk uses an explicit stack, so deep documents cannot overflow
-- Lua's call stack.
local core = require("@std.xml.native")

---@class std.xml
local xml = {}

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function check_opts(opts, n, func)
  if opts == nil then return {} end
  if type(opts) ~= "table" then
    error(("bad argument #%d to '%s' (table expected, got %s)"):format(n, func, type(opts)), 3)
  end
  return opts
end

-- --- elements ---------------------------------------------------------------

--- An element: `tag`, `attrs` and its children (elements, strings, and
--- `{comment = "…"}` when comments are kept) in the array part.
---@class std.xml.element
---@field tag string
---@field attrs table<string, string>
---@field [integer] std.xml.element|string|{comment: string}
local Element = {}
Element.__index = Element

--- All the text inside the element, in document order.
---
--- ```lua
--- xml.decode("<p>Hi <b>there</b></p>"):text()  --> "Hi there"
--- ```
---@return string
function Element:text()
  local out, stack = {}, { { self, 1 } }
  while #stack > 0 do
    local top = stack[#stack]
    local node, i = top[1], top[2]
    local child = node[i]
    if child == nil then
      stack[#stack] = nil
    else
      top[2] = i + 1
      if type(child) == "string" then
        out[#out + 1] = child
      elseif type(child) == "table" and child.tag then
        stack[#stack + 1] = { child, 1 }
      end
    end
  end
  return table.concat(out)
end

--- The child elements, all or those with a tag.
---
--- ```lua
--- # local text = "<feed><entry/><entry/></feed>"
--- # local channel = xml.decode("<channel><item>a</item><item>b</item></channel>")
--- # local doc = xml.decode('<p><a href="x">x</a></p>')
--- # local item = xml.decode('<item><title>T</title><link href="u"/></item>')
--- # local file = {chunks = function() return coroutine.wrap(function() coroutine.yield("<rss><item/></rss>") end) end}
--- for _, item in ipairs(channel:children("item")) do print(item:text()) end
--- ```
---@param tag? string
---@return std.xml.element[]
function Element:children(tag)
  local out = {}
  for _, child in ipairs(self) do
    if type(child) == "table" and child.tag and (tag == nil or child.tag == tag) then out[#out + 1] = child end
  end
  return out
end

-- --- parsing ----------------------------------------------------------------

-- Runs the events of a feed through `handle(kind, a, b)`.
local function dispatch(events, handle)
  local i, n = 1, #events
  while i <= n do
    local kind = events[i]
    if kind == "start" or kind == "pi" then
      handle(kind, events[i + 1], events[i + 2])
      i = i + 3
    else
      handle(kind, events[i + 1])
      i = i + 2
    end
  end
end

--- Parses a document into its root element. Text that is only whitespace
--- is dropped unless `opts.whitespace`; comments are kept with
--- `opts.comments`; with `opts.namespaces`, names are `"{uri}local"` and
--- `xmlns` attributes are consumed. On a document that is not well formed
--- it returns `nil`, a message with line and column, and `"invalid"`.
--- External entities are never loaded, and entity expansion is limited.
---
--- ```lua
--- # local text = "<feed><entry/><entry/></feed>"
--- # local channel = xml.decode("<channel><item>a</item><item>b</item></channel>")
--- # local doc = xml.decode('<p><a href="x">x</a></p>')
--- # local item = xml.decode('<item><title>T</title><link href="u"/></item>')
--- # local file = {chunks = function() return coroutine.wrap(function() coroutine.yield("<rss><item/></rss>") end) end}
--- local feed = assert(xml.decode(text))
--- print(feed.tag, #feed:children("entry"))
--- ```
---@param text string
---@param opts? std.xml.decode_options
---@return std.xml.element? root
---@return string? err
---@return string? code a stable error code (internals/specs/std-conventions.md)
function xml.decode(text, opts)
  check_string(text, 1, "decode")
  opts = check_opts(opts, 2, "decode")
  local root
  local stack = {}
  local function handle(kind, a, b)
    local parent = stack[#stack]
    if kind == "start" then
      local element = setmetatable({ tag = a, attrs = b }, Element)
      if parent then parent[#parent + 1] = element else root = element end
      stack[#stack + 1] = element
    elseif kind == "finish" then
      stack[#stack] = nil
    elseif kind == "text" then
      if parent and (opts.whitespace or a:find("%S")) then parent[#parent + 1] = a end
    elseif kind == "comment" then
      if parent and opts.comments then parent[#parent + 1] = { comment = a } end
    end
  end
  local parser = core.new(opts.namespaces)
  local events, err = parser:feed(text, true)
  if err then return nil, "xml.decode: " .. err, "invalid" end
  dispatch(events, handle)
  return root
end

---@class std.xml.parser
---@field private core any
---@field private handlers table
---@field private failed? string
local Parser = {}
Parser.__index = Parser

--- Parses the next piece of the document (any size, cut anywhere) and
--- calls the handlers for what it completes.
---@param chunk string
---@return true? ok
---@return string? err
---@return string? code a stable error code (internals/specs/std-conventions.md)
function Parser:feed(chunk)
  check_string(chunk, 1, "feed")
  return self:_run(chunk, false)
end

--- Ends the document: checks that it is complete.
---@return true? ok
---@return string? err
---@return string? code a stable error code (internals/specs/std-conventions.md)
function Parser:close()
  return self:_run("", true)
end

function Parser:_run(chunk, final)
  if self.failed then return nil, self.failed, "invalid" end
  local events, err = self.core:feed(chunk, final)
  local handlers = self.handlers
  dispatch(events, function(kind, a, b)
    local handler = handlers[kind]
    if handler then handler(a, b) end
  end)
  if err then
    self.failed = "xml.parser: " .. err
    return nil, self.failed, "invalid"
  end
  return true
end

--- A streaming parser: `feed` it pieces of a document and `close` it; it
--- calls `handlers.start(tag, attrs)`, `finish(tag)`, `text(s)` (runs of
--- character data, merged), `comment(s)`, `pi(target, data)` and
--- `doctype(name)` as it goes. Memory stays bounded by the largest piece
--- of text, not by the document. Options: `namespaces`.
---
--- ```lua
--- # local text = "<feed><entry/><entry/></feed>"
--- # local channel = xml.decode("<channel><item>a</item><item>b</item></channel>")
--- # local doc = xml.decode('<p><a href="x">x</a></p>')
--- # local item = xml.decode('<item><title>T</title><link href="u"/></item>')
--- # local file = {chunks = function() return coroutine.wrap(function() coroutine.yield("<rss><item/></rss>") end) end}
--- local count = 0
--- local parser = xml.parser({start = function(tag) if tag == "item" then count = count + 1 end end})
--- for chunk in file:chunks() do assert(parser:feed(chunk)) end
--- assert(parser:close())
--- ```
---@param handlers std.xml.handlers
---@param opts? {namespaces?: boolean}
---@return std.xml.parser
function xml.parser(handlers, opts)
  if type(handlers) ~= "table" then
    error(("bad argument #1 to 'parser' (table expected, got %s)"):format(type(handlers)), 2)
  end
  opts = check_opts(opts, 2, "parser")
  return setmetatable({ core = core.new(opts.namespaces), handlers = handlers }, Parser)
end

-- --- queries ----------------------------------------------------------------

-- A path: steps {axis = "child"|"descendant", test = name|"*"|".."|".",
-- predicates = {...}}, and a final {attr = name} or {text = true}.
local function compile_path(path)
  local steps, final = {}, nil
  local i, n = 1, #path
  local axis = "child"
  if path:sub(1, 2) == "//" then
    axis, i = "descendant", 3
  elseif path:sub(1, 1) == "/" then
    axis, i = "self", 2
  end
  while i <= n do
    local attr = path:match("^@([%w_:%-%.{}/]+)$", i)
    if attr then
      final = { attr = attr }
      break
    end
    if path:sub(i) == "text()" then
      final = { text = true }
      break
    end
    local test, after = path:match("^([%w_:%-%.{}*]+)()", i)
    if not test then
      if path:sub(i, i + 1) == ".." then
        test, after = "..", i + 2
      else
        error(("xml: invalid path %q at %d"):format(path, i), 3)
      end
    end
    local step = { axis = axis, test = test, predicates = {} }
    i = after
    while path:sub(i, i) == "[" do
      local close = path:find("]", i, true)
      if not close then error(("xml: invalid path %q: unclosed ["):format(path), 3) end
      local body = path:sub(i + 1, close - 1)
      local index = tonumber(body)
      local name, value = body:match("^@([^=]+)=['\"](.*)['\"]$")
      if index and index >= 1 and index == math.floor(index) then
        step.predicates[#step.predicates + 1] = { index = index }
      elseif name then
        step.predicates[#step.predicates + 1] = { attr = name, value = value }
      elseif body:match("^@[^=%s]+$") then
        step.predicates[#step.predicates + 1] = { attr = body:sub(2) }
      else
        error(("xml: invalid path %q: predicate [%s]"):format(path, body), 3)
      end
      i = close + 1
    end
    steps[#steps + 1] = step
    if i > n then break end
    if path:sub(i, i + 1) == "//" then
      axis, i = "descendant", i + 2
    elseif path:sub(i, i) == "/" then
      axis, i = "child", i + 1
    else
      error(("xml: invalid path %q at %d"):format(path, i), 3)
    end
    if i > n then error(("xml: invalid path %q: ends with /"):format(path), 3) end
  end
  return steps, final
end

local function is_element(x) return type(x) == "table" and x.tag ~= nil end

-- Every element below `node`, in document order.
local function descendants(node, out)
  local stack = { { node, 1 } }
  while #stack > 0 do
    local top = stack[#stack]
    local child = top[1][top[2]]
    if child == nil then
      stack[#stack] = nil
    else
      top[2] = top[2] + 1
      if is_element(child) then
        out[#out + 1] = child
        stack[#stack + 1] = { child, 1 }
      end
    end
  end
  return out
end

-- The parent of each element below `root`.
local function parents_of(root)
  local parents = {}
  for _, element in ipairs(descendants(root, {})) do
    for _, child in ipairs(element) do
      if is_element(child) then parents[child] = element end
    end
  end
  for _, child in ipairs(root) do
    if is_element(child) then parents[child] = root end
  end
  return parents
end

local function matches(element, test)
  return test == "*" or element.tag == test
end

local function evaluate(node, path)
  local steps, final = compile_path(path)
  local parents
  local current = { node }
  for _, step in ipairs(steps) do
    local found, seen = {}, {}
    for _, context in ipairs(current) do
      local candidates
      if step.test == ".." then
        parents = parents or parents_of(node)
        candidates = { parents[context] }
      elseif step.test == "." then
        candidates = { context }
      elseif step.axis == "self" then
        candidates = matches(context, step.test) and { context } or {}
      elseif step.axis == "descendant" then
        candidates = {}
        if matches(context, step.test) and context == node then candidates[1] = context end
        for _, d in ipairs(descendants(context, {})) do
          if matches(d, step.test) then candidates[#candidates + 1] = d end
        end
      else
        candidates = {}
        for _, child in ipairs(context) do
          if is_element(child) and matches(child, step.test) then candidates[#candidates + 1] = child end
        end
      end
      for _, predicate in ipairs(step.predicates) do
        local kept = {}
        for position, candidate in ipairs(candidates) do
          local ok
          if predicate.index then
            ok = position == predicate.index
          elseif predicate.value then
            ok = candidate.attrs[predicate.attr] == predicate.value
          else
            ok = candidate.attrs[predicate.attr] ~= nil
          end
          if ok then kept[#kept + 1] = candidate end
        end
        candidates = kept
      end
      for _, candidate in ipairs(candidates) do
        if not seen[candidate] then
          seen[candidate] = true
          found[#found + 1] = candidate
        end
      end
    end
    current = found
  end
  if not final then return current end
  local values = {}
  for _, element in ipairs(current) do
    if final.attr then
      values[#values + 1] = element.attrs[final.attr]
    else
      local parts = {}
      for _, child in ipairs(element) do
        if type(child) == "string" then parts[#parts + 1] = child end
      end
      if #parts > 0 then values[#values + 1] = table.concat(parts) end
    end
  end
  return values
end

local function check_node(node, func)
  if not is_element(node) then
    error(("bad argument #1 to '%s' (element expected, got %s)"):format(func, type(node)), 3)
  end
end

--- Every match of a path below an element: a small XPath. Steps are
--- separated by `/` (children) or `//` (descendants); a step is a tag,
--- `*`, `.` or `..`, with predicates `[@attr]`, `[@attr='v']` or `[n]`
--- (1-based, among the step's matches for each context); a path may end
--- with `@attr` (attribute values) or `text()` (each element's own
--- text). A leading `/` matches the element itself; `//` searches it and
--- its descendants. An invalid path raises.
---
--- ```lua
--- # local text = "<feed><entry/><entry/></feed>"
--- # local channel = xml.decode("<channel><item>a</item><item>b</item></channel>")
--- # local doc = xml.decode('<p><a href="x">x</a></p>')
--- # local item = xml.decode('<item><title>T</title><link href="u"/></item>')
--- # local file = {chunks = function() return coroutine.wrap(function() coroutine.yield("<rss><item/></rss>") end) end}
--- for _, link in ipairs(xml.find_all(doc, "//a[@href]/@href")) do print(link) end
--- ```
---@param node std.xml.element
---@param path string
---@return (std.xml.element|string)[]
function xml.find_all(node, path)
  check_node(node, "find_all")
  check_string(path, 2, "find_all")
  return evaluate(node, path)
end

--- The first match of a path (see `find_all`), or `nil`.
---
--- ```lua
--- # local text = "<feed><entry/><entry/></feed>"
--- # local channel = xml.decode("<channel><item>a</item><item>b</item></channel>")
--- # local doc = xml.decode('<p><a href="x">x</a></p>')
--- # local item = xml.decode('<item><title>T</title><link href="u"/></item>')
--- # local file = {chunks = function() return coroutine.wrap(function() coroutine.yield("<rss><item/></rss>") end) end}
--- print(xml.find(item, "title"):text(), xml.find(item, "link/@href"))
--- ```
---@param node std.xml.element
---@param path string
---@return std.xml.element|string|nil
function xml.find(node, path)
  check_node(node, "find")
  check_string(path, 2, "find")
  return evaluate(node, path)[1]
end

-- --- writing ----------------------------------------------------------------

local ESCAPE = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

--- `s` with `&`, `<`, `>`, `"` and `'` escaped: safe as text and inside
--- attribute values.
---
--- ```lua
--- xml.escape([[a < b & "c"]])  --> "a &lt; b &amp; &quot;c&quot;"
--- ```
---@param s string
---@return string
function xml.escape(s)
  check_string(s, 1, "escape")
  return (s:gsub("[&<>\"']", ESCAPE))
end

-- XML names (letters, digits, _ : . - and any non-ASCII byte; not
-- starting with a digit, . or -), also in the "{uri}local" form.
local function check_name(name, what)
  local plain = type(name) == "string" and name:gsub("^{[^}]*}", "") or nil
  if not plain or not plain:match("^[%a_:\128-\255][%w_:%.%-\128-\255]*$") then
    error(("xml.encode: invalid %s name %s"):format(what, tostring(name)), 4)
  end
  return name
end

local function attributes(element)
  local attrs = element.attrs or {}
  if type(attrs) ~= "table" then error("xml.encode: attrs must be a table", 4) end
  local names = {}
  for name in pairs(attrs) do names[#names + 1] = check_name(name, "attribute") end
  table.sort(names)
  local out = {}
  for _, name in ipairs(names) do
    out[#out + 1] = (' %s="%s"'):format(name, (tostring(attrs[name]):gsub("[&<>\"'\n\r\t]", function(c)
      return ESCAPE[c] or ("&#%d;"):format(c:byte())
    end)))
  end
  return table.concat(out)
end

--- Writes an element (a table with `tag`, optional `attrs` and children)
--- as XML: attributes sorted and escaped, text escaped, empty elements as
--- `<tag/>`. `opts.pretty` indents elements that hold only elements (text
--- is never changed); `opts.declaration` starts with
--- `<?xml version="1.0" encoding="UTF-8"?>`. Invalid names, cycles and
--- comments with `--` raise.
---
--- ```lua
--- xml.encode({tag = "svg", attrs = {width = "10"}, {tag = "rect", attrs = {x = "1"}}}, {pretty = true})
--- ```
---@param element std.xml.element|{tag: string, attrs?: table}
---@param opts? {pretty?: boolean, indent?: string, declaration?: boolean}
---@return string
function xml.encode(element, opts)
  if not is_element(element) then
    error(("bad argument #1 to 'encode' (element expected, got %s)"):format(type(element)), 2)
  end
  opts = check_opts(opts, 2, "encode")
  local pretty, indent = opts.pretty, opts.indent or "  "
  local out = {}
  if opts.declaration then out[1] = '<?xml version="1.0" encoding="UTF-8"?>' .. (pretty and "\n" or "") end
  local open = {}
  -- Each frame: {element, next child, depth, block (children on own lines)}
  local stack = {}
  local function start(node, depth)
    if open[node] then error("xml.encode: an element contains itself (a cycle)", 3) end
    local tag = check_name(node.tag, "element")
    local pad = pretty and indent:rep(depth) or ""
    if #node == 0 then
      out[#out + 1] = ("%s<%s%s/>%s"):format(pad, tag, attributes(node), pretty and "\n" or "")
      return
    end
    local block = pretty
    for _, child in ipairs(node) do
      if type(child) == "string" then block = false end
    end
    open[node] = true
    out[#out + 1] = ("%s<%s%s>%s"):format(pad, tag, attributes(node), block and "\n" or "")
    stack[#stack + 1] = { node, 1, depth, block }
  end
  start(element, 0)
  while #stack > 0 do
    local frame = stack[#stack]
    local node, i, depth, block = frame[1], frame[2], frame[3], frame[4]
    local child = node[i]
    if child == nil then
      stack[#stack] = nil
      open[node] = nil
      local parent = stack[#stack]
      local pad = block and indent:rep(depth) or ""
      local after = pretty and (parent == nil or parent[4]) and "\n" or ""
      out[#out + 1] = ("%s</%s>%s"):format(pad, node.tag, after)
    else
      frame[2] = i + 1
      if type(child) == "string" then
        out[#out + 1] = (child:gsub("[&<>]", ESCAPE))
      elseif type(child) == "table" and child.comment ~= nil then
        local text = tostring(child.comment)
        if text:find("--", 1, true) or text:sub(-1) == "-" then
          error("xml.encode: a comment cannot contain -- or end with -", 2)
        end
        local pad = block and indent:rep(depth + 1) or ""
        out[#out + 1] = ("%s<!--%s-->%s"):format(pad, text, block and "\n" or "")
      elseif is_element(child) then
        if block then
          start(child, depth + 1)
        else
          local saved = pretty
          pretty = false
          start(child, 0)
          pretty = saved
          if stack[#stack][1] == child then stack[#stack][4] = false end
        end
      else
        error(("xml.encode: a child cannot be a %s"):format(type(child)), 2)
      end
    end
  end
  return table.concat(out)
end

---@class std.xml.decode_options
---@field whitespace? boolean keep text that is only whitespace
---@field comments? boolean keep comments as `{comment = "…"}`
---@field namespaces? boolean names as `"{uri}local"`

---@class std.xml.handlers
---@field start? fun(tag: string, attrs: table<string, string>)
---@field finish? fun(tag: string)
---@field text? fun(s: string)
---@field comment? fun(s: string)
---@field pi? fun(target: string, data: string)
---@field doctype? fun(name: string)

return xml

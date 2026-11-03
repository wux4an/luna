-- Reads, queries and writes XML documents.
--
-- [`decode`] parses a whole document into elements. [`parser`] reads a document
-- in pieces and calls handlers as it goes, for documents too large to hold.
-- [`find_all`] and [`find`] select elements and values with a small XPath, and
-- [`encode`] writes elements back as XML. External entities are never loaded.
--
-- # Examples
--
-- ```lua
-- local feed = assert(xml.decode('<feed><entry id="1"/><entry id="2"/></feed>'))
-- #feed:children("entry") --> 2
-- xml.find_all(feed, "entry/@id") --> {"1", "2"}
-- ```
--
-- # Topics
--
-- ## Reading whole documents
-- - [`decode`]
-- - [`find_all`]
-- - [`find`]
--
-- ## Reading in pieces
-- - [`parser`]
--
-- ## Writing
-- - [`escape`]
-- - [`encode`]

-- (Developer notes: expat parses (the native core src/std/xml/native.c,
-- @std.xml.native); the walks use explicit stacks, so deep documents cannot
-- overflow Lua's call stack. internals/specs/std-xml.md.)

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

--- An element: its `tag`, its `attrs` and its children. The children are in the
--- array part: other elements, runs of text, and `{comment = "…"}` tables when
--- comments are kept.
---
--- # Examples
---
--- ```lua
--- local e = xml.decode('<a x="1">t</a>')
--- e.tag --> "a"
--- e.attrs.x --> "1"
--- e[1] --> "t"
--- ```
---@class std.xml.element
---@field tag string the element's name; with `namespaces`, `"{uri}local"`
---@field attrs table<string, string> the attributes, by name
---@field [integer] std.xml.element|string|{comment: string} the children, in order
local Element = {}
Element.__index = Element

--- Returns all the text inside the element, in document order.
---
--- # Examples
---
--- ```lua
--- xml.decode("<p>Hi <b>there</b></p>"):text() --> "Hi there"
--- ```
---@return string text the text of the element and of its descendants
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

--- Returns the child elements, or only those named `tag`.
---
--- # Examples
---
--- ```lua
--- local channel = xml.decode("<channel><item>a</item><item>b</item><x/></channel>")
--- #channel:children("item") --> 2
--- ```
---@param tag? string the name the children must have; all of them when omitted
---@return std.xml.element[] children the child elements, in order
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

--- Parses a document and returns its root element.
---
--- Text that is only whitespace is dropped, unless `opts.whitespace` keeps it.
--- `opts.comments` keeps the comments. With `opts.namespaces`, a name is
--- `"{uri}local"` and the `xmlns` attributes are consumed. External entities are
--- never loaded, and entity expansion is limited.
---
--- # Examples
---
--- ```lua
--- local feed = assert(xml.decode("<feed><entry/><entry/></feed>"))
--- feed.tag --> "feed"
--- #feed:children("entry") --> 2
--- ```
---
--- Comments and whitespace are kept with their options:
---
--- ```lua
--- xml.decode("<a><!-- hi --></a>", { comments = true })[1].comment --> " hi "
--- #xml.decode("<a> </a>", { whitespace = true }) --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: the document is not well formed. The message names the line and
---  the column.
---
--- ```lua
--- local root, message, code = xml.decode("<a><b></a>")
--- code --> "invalid"
--- message --> "xml.decode: line 1, column 9: mismatched tag"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---
--- ```lua should-raise
--- xml.decode(nil)
--- ```
---@param text string the XML document
---@param opts? std.xml.decode_options how to read it
---@return std.xml.element? root the root element
---@return string? err why the document is not well formed, with its line and column
---@return string? code a stable error code (see Errors)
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

--- A streaming parser, made by [`parser`]. Feed it pieces of a document, then
--- close it.
---
--- # Examples
---
--- ```lua
--- local count = 0
--- local parser = xml.parser({ start = function(tag) if tag == "item" then count = count + 1 end end })
--- parser:feed("<rss><it")
--- parser:feed("em/><item/></rss>")
--- parser:close()
--- count --> 2
--- ```
---@class std.xml.parser
---@field private core any
---@field private handlers table
---@field private failed? string
local Parser = {}
Parser.__index = Parser

--- Parses the next piece of the document, of any size and cut anywhere, and
--- calls the handlers for what it completes.
---
--- # Examples
---
--- ```lua
--- local parser = xml.parser({})
--- parser:feed("<a>") --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: the document is not well formed up to this piece. Later pieces
---  return the same error.
---
--- ```lua
--- local ok, message, code = xml.parser({}):feed("<a></b>")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `chunk` is not a string.
---
--- ```lua should-raise
--- xml.parser({}):feed(1)
--- ```
---@param chunk string the next piece of the document
---@return true? ok true when the piece was read
---@return string? err why the document is not well formed
---@return string? code a stable error code (see Errors)
function Parser:feed(chunk)
  check_string(chunk, 1, "feed")
  return self:_run(chunk, false)
end

--- Ends the document and checks that it is complete.
---
--- # Examples
---
--- ```lua
--- local parser = xml.parser({})
--- parser:feed("<a/>")
--- parser:close() --> true
--- ```
---
--- An unfinished document is an error:
---
--- ```lua
--- local parser = xml.parser({})
--- parser:feed("<a>")
--- local ok, message, code = parser:close()
--- code --> "invalid"
--- ```
---@return true? ok true when the document is complete
---@return string? err why the document is incomplete
---@return string? code a stable error code (see Errors)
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

--- The options of [`parser`].
---@class std.xml.parser_options
---@field namespaces? boolean names as `"{uri}local"`; default `false`

--- Makes a streaming parser that calls `handlers` as it reads a document.
---
--- The handlers are `start(tag, attrs)`, `finish(tag)`, `text(s)` (runs of
--- character data, merged), `comment(s)`, `pi(target, data)` and
--- `doctype(name)`. The memory it needs is set by the largest run of text, not
--- by the size of the document.
---
--- # Examples
---
--- ```lua
--- local words = {}
--- local parser = xml.parser({ text = function(s) words[#words + 1] = s end })
--- parser:feed("<p>Hello <b>there</b></p>")
--- parser:close()
--- words --> {"Hello ", "there"}
--- ```
---
--- # Raises
---
--- Raises if `handlers` is not a table.
---
--- ```lua should-raise
--- xml.parser("handlers")
--- ```
---@param handlers std.xml.handlers the functions to call
---@param opts? std.xml.parser_options names as `"{uri}local"`, as in [`decode`]
---@return std.xml.parser parser the parser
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

--- Returns every match of `path` below `node`, using a small XPath.
---
--- Steps are separated by `/` (children) or `//` (descendants). A step is a tag,
--- `*`, `.` or `..`, with predicates `[@attr]`, `[@attr='v']` or `[n]`: `n` is
--- 1-based, among the matches of the step for each context. A path may end with
--- `@attr` (the attribute values) or `text()` (the text of each element). A
--- leading `/` matches `node` itself, and `//` searches it and its descendants.
---
--- # Examples
---
--- ```lua
--- local doc = xml.decode('<p><a href="x">x</a></p>')
--- xml.find_all(doc, "//a[@href]/@href") --> {"x"}
--- xml.find_all(doc, "//a/text()") --> {"x"}
--- ```
---
--- The predicate `[2]` keeps the second match of each step:
---
--- ```lua
--- local feed = xml.decode('<feed><entry id="1"/><entry id="2"/></feed>')
--- xml.find_all(feed, "entry[2]/@id") --> {"2"}
--- ```
---
--- # Raises
---
--- Raises if `node` is not an element, `path` is not a string, or `path` is not
--- valid: for example, it ends with `/`.
---
--- ```lua should-raise
--- xml.find_all(xml.decode("<a/>"), "a/")
--- ```
---@param node std.xml.element the element to search below
---@param path string the path, such as `"//a[@href]/@href"`
---@return (std.xml.element|string)[] matches the elements, or the values of `@attr` and `text()`
function xml.find_all(node, path)
  check_node(node, "find_all")
  check_string(path, 2, "find_all")
  return evaluate(node, path)
end

--- Returns the first match of `path` (see [`find_all`]), or `nil` when there is
--- none.
---
--- # Examples
---
--- ```lua
--- local item = xml.decode('<item><title>T</title><link href="u"/></item>')
--- xml.find(item, "title"):text() --> "T"
--- xml.find(item, "link/@href") --> "u"
--- xml.find(item, "missing") --> nil
--- ```
---
--- # Raises
---
--- Raises if `node` is not an element, or `path` is not valid.
---
--- ```lua should-raise
--- xml.find(xml.decode("<a/>"), "a/")
--- ```
---@param node std.xml.element the element to search below
---@param path string the path, such as `"title"` or `"link/@href"`
---@return std.xml.element|string|nil match the first match
function xml.find(node, path)
  check_node(node, "find")
  check_string(path, 2, "find")
  return evaluate(node, path)[1]
end

-- --- writing ----------------------------------------------------------------

local ESCAPE = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

--- Returns `s` with `&`, `<`, `>`, `"` and `'` escaped. The result is safe as
--- text, and inside an attribute value.
---
--- # Examples
---
--- ```lua
--- xml.escape([[a < b & "c"]]) --> "a &lt; b &amp; &quot;c&quot;"
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---
--- ```lua should-raise
--- xml.escape(1)
--- ```
---@param s string the text to escape
---@return string escaped the escaped text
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

--- The options of [`encode`].
---@class std.xml.encode_options
---@field pretty? boolean puts each element that holds only elements on its own lines; default `false`
---@field indent? string the indentation of one level; default two spaces
---@field declaration? boolean starts the text with an XML declaration; default `false`

--- Writes an element as XML text. Attributes are sorted and escaped, and an
--- element with no children is written `<tag/>`.
---
--- Text is never changed.
---
--- # Examples
---
--- ```lua
--- xml.encode({ tag = "a", attrs = { x = "1" }, "t" }) --> '<a x="1">t</a>'
--- ```
---
--- With `pretty`:
---
--- ```lua
--- xml.encode({ tag = "svg", attrs = { width = "10" }, { tag = "rect", attrs = { x = "1" } } }, { pretty = true })
---  --> '<svg width="10">\n  <rect x="1"/>\n</svg>\n'
--- ```
---
--- With the declaration:
---
--- ```lua
--- xml.encode({ tag = "a" }, { declaration = true }) --> '<?xml version="1.0" encoding="UTF-8"?><a/>'
--- ```
---
--- # Raises
---
--- Raises for a name that is not valid XML, a cycle, a comment that contains `--`
--- or ends with `-`, a child that is not text, an element or a comment, or an
--- argument that is not an element.
---
--- ```lua should-raise
--- xml.encode({ tag = "1bad" })
--- ```
---@param element std.xml.element|{tag: string, attrs?: table} the element to write
---@param opts? std.xml.encode_options how to write it
---@return string text the XML text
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

--- The options of [`decode`].
---
--- # Examples
---
--- ```lua
--- #xml.decode("<a> </a>", { whitespace = true }) --> 1
--- ```
---@class std.xml.decode_options
---@field whitespace? boolean keep text that is only whitespace; default `false`
---@field comments? boolean keep comments as `{comment = "…"}`; default `false`
---@field namespaces? boolean names as `"{uri}local"`; default `false`

--- The functions that [`parser`] calls as it reads a document. Each one is
--- optional.
---
--- # Examples
---
--- ```lua
--- local texts = {}
--- local parser = xml.parser({ text = function(s) texts[#texts + 1] = s end })
--- parser:feed("<a>x</a>")
--- parser:close()
--- texts --> {"x"}
--- ```
---@class std.xml.handlers
--- Called for each start tag, with its name and its attributes.
---
--- # Examples
---
--- ```lua
--- local ids = {}
--- local parser = xml.parser({ start = function(_, attrs) if attrs.id then ids[#ids + 1] = attrs.id end end })
--- parser:feed('<feed><entry id="1"/><entry id="2"/></feed>')
--- parser:close()
--- ids --> {"1", "2"}
--- ```
---@field start? fun(tag: string, attrs: table<string, string>) called for each start tag, with its name and attributes
--- Called for each end tag, with its name. The tags of an element come out in the order they close.
---
--- # Examples
---
--- ```lua
--- local closed = {}
--- local parser = xml.parser({ finish = function(tag) closed[#closed + 1] = tag end })
--- parser:feed("<a><b/></a>")
--- parser:close()
--- closed --> {"b", "a"}
--- ```
---@field finish? fun(tag: string) called for each end tag, with its name
--- Called for each run of character data. Text that a tag splits comes as separate runs.
---
--- # Examples
---
--- ```lua
--- local runs = {}
--- local parser = xml.parser({ text = function(s) runs[#runs + 1] = s end })
--- parser:feed("<p>Hello <b>there</b></p>")
--- parser:close()
--- runs --> {"Hello ", "there"}
--- ```
---@field text? fun(s: string) called for each run of character data
--- Called for each comment, with the text between `<!--` and `-->`.
---
--- # Examples
---
--- ```lua
--- local notes = {}
--- local parser = xml.parser({ comment = function(s) notes[#notes + 1] = s end })
--- parser:feed("<a><!-- note --></a>")
--- parser:close()
--- notes --> {" note "}
--- ```
---@field comment? fun(s: string) called for each comment
--- Called for each processing instruction, with its target and its data.
---
--- # Examples
---
--- ```lua
--- local found = {}
--- local parser = xml.parser({ pi = function(target, data) found[#found + 1] = target .. " " .. data end })
--- parser:feed('<?xml-stylesheet href="s.css"?><a/>')
--- parser:close()
--- found --> {'xml-stylesheet href="s.css"'}
--- ```
---@field pi? fun(target: string, data: string) called for each processing instruction
--- Called for the document type declaration, with the name of its root element.
---
--- # Examples
---
--- ```lua
--- local names = {}
--- local parser = xml.parser({ doctype = function(name) names[#names + 1] = name end })
--- parser:feed("<!DOCTYPE note><note/>")
--- parser:close()
--- names --> {"note"}
--- ```
---@field doctype? fun(name: string) called for the document type declaration

return xml

-- @std.html: HTML as browsers see it (internals/specs/std-html.md). Escaping,
-- character references, and HTML5 parsing (lexbor, in the native core
-- src/std/html/native.c, @std.html.native) into a document whose nodes
-- are found with CSS selectors, changed and serialized.
local core = require("@std.html.native")

---@class std.html
local html = {}

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local ESCAPE = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }

--- `s` with `&`, `<`, `>`, `"` and `'` escaped: safe as text and inside
--- quoted attribute values.
---
--- ```lua
--- html.escape([[<a href="x">Tom & Jerry</a>]])
--- --> "&lt;a href=&quot;x&quot;&gt;Tom &amp; Jerry&lt;/a&gt;"
--- ```
---@param s string
---@return string
function html.escape(s)
  check_string(s, 1, "escape")
  return (s:gsub("[&<>\"']", ESCAPE))
end

--- `s` with every named and numeric character reference decoded by
--- HTML5's rules for text (as a browser reads them in an element's text).
---
--- ```lua
--- html.unescape("caf&eacute; &#x1F319; &amp;")  --> "café 🌙 &"
--- ```
---@param s string
---@return string
function html.unescape(s)
  check_string(s, 1, "unescape")
  return core.unescape(s)
end

---@class std.html.node
---@field type "document"|"element"|"text"|"comment"|"doctype"|"fragment"|string
---@field tag? string lowercase tag name of an element
---@field namespace? "html"|"svg"|"math" an element's namespace
local Node = {}

local methods = core.node_metatable.methods

--- An attribute's value, or `nil`.
---@param name string
---@return string?
function Node:attr(name)
  check_string(name, 1, "attr")
  return methods.attr(self, name)
end

--- Every attribute as `{name = value}`.
---@return table<string, string>
function Node:attrs() return methods.attrs(self) end

--- The text content: all descendant text.
---@return string
function Node:text() return methods.text(self) end

--- The node serialized as HTML (a document: its whole content).
---@return string
function Node:html() return methods.html(self, false) end

--- The node's content serialized as HTML.
---@return string
function Node:inner_html() return methods.html(self, true) end

--- The child nodes (elements, text, comments…), in order.
---@return std.html.node[]
function Node:children() return methods.children(self) end

--- The parent node, or `nil`.
---@return std.html.node?
function Node:parent() return methods.parent(self) end

--- The next sibling node, or `nil`.
---@return std.html.node?
function Node:next() return methods.next(self) end

--- The previous sibling node, or `nil`.
---@return std.html.node?
function Node:previous() return methods.previous(self) end

--- A doctype's `{name, public_id, system_id}`, or `nil` for other nodes.
---@return {name: string, public_id: string, system_id: string}?
function Node:doctype()
  local name, public_id, system_id = methods.doctype(self)
  if name == nil then return nil end
  return { name = name, public_id = public_id, system_id = system_id }
end

--- The descendants matching a CSS selector, in document order, without
--- duplicates. An invalid selector raises.
---
--- ```lua
--- # local page = "<html><head><title>Luna</title></head><body><article><a href='/x'>x</a></article><ul></ul></body></html>"
--- # local doc = html.parse(page)
--- for _, a in ipairs(doc:select("article a[href]")) do print(a:attr("href")) end
--- ```
---@param css string
---@return std.html.node[]
function Node:select(css)
  check_string(css, 1, "select")
  return methods.select(self, css, false)
end

--- The first descendant matching a CSS selector, or `nil`.
---@param css string
---@return std.html.node?
function Node:select_one(css)
  check_string(css, 1, "select_one")
  return methods.select(self, css, true)[1]
end

--- Sets an attribute; returns the node.
---@param name string
---@param value any
---@return std.html.node
function Node:set_attr(name, value)
  check_string(name, 1, "set_attr")
  return methods.set_attr(self, name, tostring(value))
end

--- Removes an attribute; returns the node.
---@param name string
---@return std.html.node
function Node:remove_attr(name)
  check_string(name, 1, "remove_attr")
  return methods.remove_attr(self, name)
end

--- Replaces the content with text (escaped when serialized); returns the
--- node. The old children are detached, not destroyed.
---@param text string
---@return std.html.node
function Node:set_text(text)
  check_string(text, 1, "set_text")
  return methods.set_text(self, text)
end

--- Replaces the content with parsed HTML; returns the node.
---@param s string
---@return std.html.node
function Node:set_inner_html(s)
  check_string(s, 1, "set_inner_html")
  return methods.set_inner_html(self, s)
end

local function inserter(where)
  return function(self, x)
    if type(x) ~= "string" and not (type(x) == "userdata" and getmetatable(x) == core.node_metatable) then
      error(("bad argument #1 to '%s' (HTML text or a node expected)"):format(where), 2)
    end
    return methods.insert(self, where, x)
  end
end

--- Inserts HTML text or a node (of the same document; it moves) as the
--- last child (`append`), the first child (`prepend`), before or after the
--- node, or in its place (`replace`); returns the node.
---
--- ```lua
--- # local page = "<html><head><title>Luna</title></head><body><article><a href='/x'>x</a></article><ul></ul></body></html>"
--- # local doc = html.parse(page)
--- doc:select_one("ul"):append("<li>new</li>")
--- ```
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.append = inserter("append")
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.prepend = inserter("prepend")
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.before = inserter("before")
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.after = inserter("after")
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.replace = inserter("replace")

--- Detaches the node from its parent (it can be inserted again); returns it.
---@return std.html.node
function Node:remove() return methods.remove(self) end

local PROPERTIES = { type = 1, tag = 2, namespace = 3 }

local mt = core.node_metatable
mt.__index = function(self, key)
  local which = PROPERTIES[key]
  if which then return (select(which, methods.info(self))) end
  return Node[key]
end
mt.__tostring = function(self) return methods.html(self, false) end

--- The document of `text`: parsing never fails, as in a browser (implied
--- `<html>`, `<head>` and `<body>`, misnested tags fixed). Input is UTF-8.
---
--- ```lua
--- # local page = "<html><head><title>Luna</title></head><body><article><a href='/x'>x</a></article><ul></ul></body></html>"
--- # local doc = html.parse(page)
--- local doc = html.parse(page)
--- print(doc:select_one("title"):text())
--- ```
---@param text string
---@return std.html.node
function html.parse(text)
  check_string(text, 1, "parse")
  return core.parse(text)
end

--- The nodes of a fragment parsed as the content of a `context` element
--- (default `"body"`), detached and ready to insert.
---
--- ```lua
--- local rows = html.fragment("<tr><td>1</td></tr>", "tbody")
--- ```
---@param text string
---@param context? string
---@return std.html.node[]
function html.fragment(text, context)
  check_string(text, 1, "fragment")
  if context ~= nil then check_string(context, 2, "fragment") end
  return core.fragment(text, context)
end

return html

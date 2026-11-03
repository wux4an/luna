-- Reads, queries and changes HTML the way a browser reads it.
--
-- [`parse`] turns a page into a document. Its nodes are found with CSS
-- selectors ([`Node:select`], [`Node:select_one`]), read, changed and written
-- back as HTML. Parsing never fails: as in a browser, a page without `html`,
-- `head` or `body` gets them, and misnested tags are fixed.
--
-- # Examples
--
-- ```lua
-- local page = html.parse("<ul><li>a</li><li>b</li></ul>")
-- #page:select("li") --> 2
-- page:select_one("li"):text() --> "a"
-- ```
--
-- # Topics
--
-- ## Escaping
-- - [`escape`]
-- - [`unescape`]
--
-- ## Parsing
-- - [`parse`]
-- - [`fragment`]

-- (Developer notes: HTML5 parsing and the selectors are lexbor, in the native
-- core src/std/html/native.c (@std.html.native); internals/specs/std-html.md.)

local core = require("@std.html.native")

---@class std.html
local html = {}

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local ESCAPE = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }

--- Returns `s` with `&`, `<`, `>`, `"` and `'` escaped. The result is safe as text,
--- and inside a quoted attribute value.
---
--- # Examples
---
--- ```lua
--- html.escape([[<a href="x">Tom & Jerry</a>]]) --> "&lt;a href=&quot;x&quot;&gt;Tom &amp; Jerry&lt;/a&gt;"
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---
--- ```lua should-raise
--- html.escape(1)
--- ```
---@param s string the text to escape
---@return string escaped the escaped text
function html.escape(s)
  check_string(s, 1, "escape")
  return (s:gsub("[&<>\"']", ESCAPE))
end

--- Returns `s` with every named and numeric character reference decoded, by the
--- rules HTML5 uses for the text of an element.
---
--- # Examples
---
--- ```lua
--- html.unescape("caf&eacute; &#x1F319; &amp;") --> "café 🌙 &"
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---
--- ```lua should-raise
--- html.unescape(nil)
--- ```
---@param s string the text with references
---@return string text the decoded text
function html.unescape(s)
  check_string(s, 1, "unescape")
  return core.unescape(s)
end

--- A node of a parsed document: an element, a run of text, a comment, a doctype
--- or the document itself. Find nodes with [`Node:select`] and [`Node:select_one`].
---
--- # Examples
---
--- ```lua
--- local node = html.parse("<p class='x'>a</p>"):select_one("p")
--- node.tag --> "p"
--- node.type --> "element"
--- node:attr("class") --> "x"
--- ```
---@class std.html.node
---@field type "document"|"element"|"text"|"comment"|"doctype"|"fragment"|string what the node is: `"element"`, `"text"` and so on
---@field tag? string the lowercase name of an element
---@field namespace? "html"|"svg"|"math" the namespace of an element
local Node = {}

local methods = core.node_metatable.methods

--- Returns the value of the attribute `name`, or `nil` when it is missing.
---
--- # Examples
---
--- ```lua
--- html.parse("<a href='/x'>x</a>"):select_one("a"):attr("href") --> "/x"
--- html.parse("<a href='/x'>x</a>"):select_one("a"):attr("id") --> nil
--- ```
---
--- # Raises
---
--- Raises if `name` is not a string.
---
--- ```lua should-raise
--- html.parse("<a>x</a>"):select_one("a"):attr(1)
--- ```
---@param name string the attribute's name
---@return string? value the value, or `nil`
function Node:attr(name)
  check_string(name, 1, "attr")
  return methods.attr(self, name)
end

--- Returns every attribute of the node as `{name = value}`.
---
--- # Examples
---
--- ```lua
--- html.parse("<a id='x' href='/y'>t</a>"):select_one("a"):attrs().href --> "/y"
--- ```
---@return table<string, string> attributes the attributes, by name
function Node:attrs() return methods.attrs(self) end

--- Returns the text of the node and of all its descendants.
---
--- # Examples
---
--- ```lua
--- html.parse("<p>a <b>b</b></p>"):select_one("p"):text() --> "a b"
--- ```
---@return string text the text, in document order
function Node:text() return methods.text(self) end

--- Returns the node serialized as HTML. For the document, that is all of it.
---
--- # Examples
---
--- ```lua
--- html.parse("<p>a</p>"):select_one("p"):html() --> "<p>a</p>"
--- ```
---@return string html the node as HTML
function Node:html() return methods.html(self, false) end

--- Returns the content of the node serialized as HTML, without the node's own tags.
---
--- # Examples
---
--- ```lua
--- html.parse("<p>a<b>b</b></p>"):select_one("p"):inner_html() --> "a<b>b</b>"
--- ```
---@return string html the content as HTML
function Node:inner_html() return methods.html(self, true) end

--- Returns the child nodes (elements, text, comments and others), in order.
---
--- # Examples
---
--- ```lua
--- #html.parse("<p>a</p>"):select_one("p"):children() --> 1
--- ```
---@return std.html.node[] children the child nodes
function Node:children() return methods.children(self) end

--- Returns the parent node, or `nil` for the document.
---
--- # Examples
---
--- ```lua
--- html.parse("<p>a</p>"):select_one("p"):parent().tag --> "body"
--- ```
---@return std.html.node? parent the parent node
function Node:parent() return methods.parent(self) end

--- Returns the next sibling node, or `nil` when there is none.
---
--- # Examples
---
--- ```lua
--- html.parse("<p>a</p><p>b</p>"):select_one("p"):next().tag --> "p"
--- ```
---@return std.html.node? sibling the next sibling
function Node:next() return methods.next(self) end

--- Returns the previous sibling node, or `nil` when there is none.
---
--- # Examples
---
--- ```lua
--- html.parse("<p>a</p><p>b</p>"):select("p")[2]:previous().tag --> "p"
--- ```
---@return std.html.node? sibling the previous sibling
function Node:previous() return methods.previous(self) end

--- Returns the `{name, public_id, system_id}` of a doctype, or `nil` for other nodes.
---
--- # Examples
---
--- ```lua
--- html.parse("<!DOCTYPE html><p>x</p>"):children()[1]:doctype().name --> "html"
--- ```
---@return {name: string, public_id: string, system_id: string}? doctype the doctype's parts
function Node:doctype()
  local name, public_id, system_id = methods.doctype(self)
  if name == nil then return nil end
  return { name = name, public_id = public_id, system_id = system_id }
end

--- Returns the descendants that match a CSS selector, in document order and
--- without duplicates.
---
--- # Examples
---
--- ```lua
--- local doc = html.parse("<article><a href='/x'>x</a></article><ul></ul>")
--- local links = doc:select("article a[href]")
--- #links --> 1
--- links[1]:attr("href") --> "/x"
--- ```
---
--- # Raises
---
--- Raises if `css` is not a valid selector.
---
--- ```lua should-raise
--- html.parse("<p>x</p>"):select("p[")
--- ```
---@param css string the CSS selector, such as `"article a[href]"`
---@return std.html.node[] matches the matching nodes
function Node:select(css)
  check_string(css, 1, "select")
  return methods.select(self, css, false)
end

--- Returns the first descendant that matches a CSS selector, or `nil`.
---
--- # Examples
---
--- ```lua
--- html.parse("<title>Luna</title>"):select_one("title"):text() --> "Luna"
--- html.parse("<p>x</p>"):select_one("table") --> nil
--- ```
---
--- # Raises
---
--- Raises if `css` is not a valid selector.
---
--- ```lua should-raise
--- html.parse("<p>x</p>"):select_one("p[")
--- ```
---@param css string the CSS selector
---@return std.html.node? match the first matching node
function Node:select_one(css)
  check_string(css, 1, "select_one")
  return methods.select(self, css, true)[1]
end

--- Sets an attribute. `value` is converted with `tostring`. Returns the node.
---
--- # Examples
---
--- ```lua
--- local link = html.parse("<a href='/x'>x</a>"):select_one("a")
--- link:set_attr("id", 7):html() --> '<a href="/x" id="7">x</a>'
--- ```
---@param name string the attribute's name
---@param value any the value
---@return std.html.node node the same node
function Node:set_attr(name, value)
  check_string(name, 1, "set_attr")
  return methods.set_attr(self, name, tostring(value))
end

--- Removes an attribute. Returns the node.
---
--- # Examples
---
--- ```lua
--- local link = html.parse("<a href='/x' id='7'>x</a>"):select_one("a")
--- link:remove_attr("href"):html() --> '<a id="7">x</a>'
--- ```
---@param name string the attribute's name
---@return std.html.node node the same node
function Node:remove_attr(name)
  check_string(name, 1, "remove_attr")
  return methods.remove_attr(self, name)
end

--- Replaces the content with `text`, escaped when it is serialized. Returns the
--- node. The old children are detached, not destroyed.
---
--- # Examples
---
--- ```lua
--- local p = html.parse("<p>a</p>"):select_one("p")
--- p:set_text("<b>x</b>"):inner_html() --> "&lt;b&gt;x&lt;/b&gt;"
--- ```
---@param text string the text
---@return std.html.node node the same node
function Node:set_text(text)
  check_string(text, 1, "set_text")
  return methods.set_text(self, text)
end

--- Replaces the content with the HTML `s`, parsed. Returns the node.
---
--- # Examples
---
--- ```lua
--- local p = html.parse("<p>a</p>"):select_one("p")
--- p:set_inner_html("<b>x</b>"):inner_html() --> "<b>x</b>"
--- ```
---@param s string the content, as HTML
---@return std.html.node node the same node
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

--- Inserts HTML text, or a node of the same document (which moves), as the last
--- child of the node. Returns the node.
---
--- # Examples
---
--- ```lua
--- local list = html.parse("<ul></ul>"):select_one("ul")
--- list:append("<li>b</li>"):inner_html() --> "<li>b</li>"
--- ```
---
--- # Raises
---
--- Raises if `x` is neither a string nor a node.
---
--- ```lua should-raise
--- html.parse("<ul></ul>"):select_one("ul"):append(1)
--- ```
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.append = inserter("append")

--- Inserts HTML text, or a node of the same document (which moves), as the first
--- child of the node. Returns the node.
---
--- # Examples
---
--- ```lua
--- local list = html.parse("<ul><li>b</li></ul>"):select_one("ul")
--- list:prepend("<li>a</li>"):inner_html() --> "<li>a</li><li>b</li>"
--- ```
---
--- # Raises
---
--- Raises if `x` is neither a string nor a node.
---
--- ```lua should-raise
--- html.parse("<ul></ul>"):select_one("ul"):prepend(1)
--- ```
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.prepend = inserter("prepend")

--- Inserts HTML text, or a node of the same document (which moves), directly before
--- the node. Returns the node.
---
--- # Examples
---
--- ```lua
--- local p = html.parse("<p>b</p>"):select_one("p")
--- p:before("<i>a</i>")
--- p:parent():inner_html() --> "<i>a</i><p>b</p>"
--- ```
---
--- # Raises
---
--- Raises if `x` is neither a string nor a node.
---
--- ```lua should-raise
--- html.parse("<p>b</p>"):select_one("p"):before(1)
--- ```
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.before = inserter("before")

--- Inserts HTML text, or a node of the same document (which moves), directly after
--- the node. Returns the node.
---
--- # Examples
---
--- ```lua
--- local p = html.parse("<p>a</p>"):select_one("p")
--- p:after("<i>b</i>")
--- p:parent():inner_html() --> "<p>a</p><i>b</i>"
--- ```
---
--- # Raises
---
--- Raises if `x` is neither a string nor a node.
---
--- ```lua should-raise
--- html.parse("<p>a</p>"):select_one("p"):after(1)
--- ```
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.after = inserter("after")

--- Replaces the node with HTML text, or with a node of the same document (which
--- moves). Returns the node, which is then detached.
---
--- # Examples
---
--- ```lua
--- local doc = html.parse("<p>a</p>")
--- doc:select_one("p"):replace("<b>x</b>")
--- doc:select_one("body"):inner_html() --> "<b>x</b>"
--- ```
---
--- # Raises
---
--- Raises if `x` is neither a string nor a node.
---
--- ```lua should-raise
--- html.parse("<p>a</p>"):select_one("p"):replace(1)
--- ```
---@type fun(self: std.html.node, x: string|std.html.node): std.html.node
Node.replace = inserter("replace")

--- Detaches the node from its parent, so it can be inserted again. Returns the node.
---
--- # Examples
---
--- ```lua
--- local doc = html.parse("<title>Luna</title>")
--- doc:select_one("title"):remove().tag --> "title"
--- doc:select_one("title") --> nil
--- ```
---@return std.html.node node the detached node
function Node:remove() return methods.remove(self) end

local PROPERTIES = { type = 1, tag = 2, namespace = 3 }

local mt = core.node_metatable
mt.__index = function(self, key)
  local which = PROPERTIES[key]
  if which then return (select(which, methods.info(self))) end
  return Node[key]
end
mt.__tostring = function(self) return methods.html(self, false) end

--- Parses `text` into a document, as a browser does. Parsing never fails: the
--- document gets the `html`, `head` and `body` elements it lacks, and misnested
--- tags are fixed. The text must be UTF-8.
---
--- # Examples
---
--- ```lua
--- local doc = html.parse("<title>Luna</title><p>a</p>")
--- doc:select_one("title"):text() --> "Luna"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---
--- ```lua should-raise
--- html.parse(nil)
--- ```
---@param text string the HTML page, as UTF-8
---@return std.html.node document the document
function html.parse(text)
  check_string(text, 1, "parse")
  return core.parse(text)
end

--- Parses `text` as the content of a `context` element, and returns its nodes,
--- detached and ready to insert.
---
--- # Examples
---
--- ```lua
--- local rows = html.fragment("<tr><td>1</td></tr>", "tbody")
--- #rows --> 1
--- rows[1].tag --> "tr"
--- ```
---
--- # Raises
---
--- Raises if `text`, or `context` when it is given, is not a string.
---
--- ```lua should-raise
--- html.fragment(1)
--- ```
---@param text string the HTML fragment
---@param context? string the element the fragment is the content of; `body` when omitted
---@return std.html.node[] nodes the top-level nodes of the fragment
function html.fragment(text, context)
  check_string(text, 1, "fragment")
  if context ~= nil then check_string(context, 2, "fragment") end
  return core.fragment(text, context)
end

return html

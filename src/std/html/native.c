/*
 *  _________________________________________
 * / luna/src/std/html/native.c              \
 * |                                         |
 * | @std.html core: lexbor documents, nodes |
 * | and selectors                           |
 * |                                         |
 * | License: MPL 2.0                        |
 * |                                         |
 * \ Copyright (c) 2026 wux4an               /
 *  -----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

#include "std/std.h"

#include "lauxlib.h"

#include <string.h>

/* deps/lexbor (scripts/deps.lock): only the modules used are installed. */
#include <lexbor/css/css.h>
#include <lexbor/html/html.h>
#include <lexbor/selectors/selectors.h>

/* The core of @std.html (internals/specs/std-html.md, @std.html.native): an
 * HTML5 document in lexbor, and node userdata over its nodes.
 *
 * Lifetimes: a document userdata owns the lexbor document (and the CSS
 * parser and selector engine, made on first use). Every node userdata has
 * the document's environment table as its own, so the document lives as
 * long as one of its nodes does. The environment holds `nodes`, a weak
 * table from lexbor node to userdata: one userdata per node, so `==` is
 * identity. Nodes are never destroyed while the document lives: changes
 * detach old children instead of destroying them (lexbor keeps them in
 * the document's arena), so no userdata can point at freed memory. */

#define DOCUMENT_META "luna.html.document"
#define NODE_META "luna.html.node"

typedef struct {
    lxb_html_document_t *document;
    lxb_css_parser_t *css;
    lxb_selectors_t *selectors;
} Document;

typedef struct {
    lxb_dom_node_t *node;
} Node;

static int document_gc(lua_State *L) {
    Document *d = (Document *)lua_touserdata(L, 1);
    if (d->selectors)
        lxb_selectors_destroy(d->selectors, true);
    if (d->css)
        lxb_css_parser_destroy(d->css, true);
    if (d->document)
        lxb_html_document_destroy(d->document);
    d->selectors = NULL;
    d->css = NULL;
    d->document = NULL;
    return 0;
}

/* A new document userdata with its environment {doc, nodes}; leaves the
 * userdata on the stack. */
static Document *new_document(lua_State *L) {
    Document *d = (Document *)lua_newuserdata(L, sizeof *d);
    memset(d, 0, sizeof *d);
    luaL_getmetatable(L, DOCUMENT_META);
    lua_setmetatable(L, -2);
    d->document = lxb_html_document_create();
    if (!d->document)
        luaL_error(L, "html: out of memory");
    lua_createtable(L, 0, 2);
    lua_pushvalue(L, -2);
    lua_setfield(L, -2, "doc");
    lua_newtable(L); /* nodes */
    lua_createtable(L, 0, 1);
    lua_pushliteral(L, "v");
    lua_setfield(L, -2, "__mode");
    lua_setmetatable(L, -2);
    lua_setfield(L, -2, "nodes");
    lua_setfenv(L, -2);
    return d;
}

/* Pushes the userdata of `node`; `env` is the stack index of the document's
 * environment table. Pushes nil for NULL. */
static void push_node(lua_State *L, int env, lxb_dom_node_t *node) {
    if (!node) {
        lua_pushnil(L);
        return;
    }
    env = env < 0 ? lua_gettop(L) + env + 1 : env;
    lua_getfield(L, env, "nodes");
    lua_pushlightuserdata(L, node);
    lua_rawget(L, -2);
    if (!lua_isnil(L, -1)) {
        lua_remove(L, -2);
        return;
    }
    lua_pop(L, 1);
    Node *n = (Node *)lua_newuserdata(L, sizeof *n);
    n->node = node;
    luaL_getmetatable(L, NODE_META);
    lua_setmetatable(L, -2);
    lua_pushvalue(L, env);
    lua_setfenv(L, -2);
    lua_pushlightuserdata(L, node);
    lua_pushvalue(L, -2);
    lua_rawset(L, -4);
    lua_remove(L, -2);
}

static Node *check_node(lua_State *L, int index) {
    return (Node *)luaL_checkudata(L, index, NODE_META);
}

/* The document of the node at `index`; pushes its environment table. */
static Document *node_document(lua_State *L, int index) {
    lua_getfenv(L, index);
    lua_getfield(L, -1, "doc");
    Document *d = (Document *)lua_touserdata(L, -1);
    lua_pop(L, 1);
    if (!d || !d->document)
        luaL_error(L, "html: the node's document is gone");
    return d;
}

static lxb_status_t add_to_buffer(const lxb_char_t *data, size_t len, void *ctx) {
    luaL_addlstring((luaL_Buffer *)ctx, (const char *)data, len);
    return LXB_STATUS_OK;
}

static const char *check_text(lua_State *L, int index, size_t *len) {
    if (lua_type(L, index) != LUA_TSTRING)
        luaL_typerror(L, index, "string");
    return lua_tolstring(L, index, len);
}

/* --- documents and fragments ------------------------------------------------ */

/* core.parse(text) -> the document node */
static int c_parse(lua_State *L) {
    size_t len;
    const char *text = check_text(L, 1, &len);
    Document *d = new_document(L);
    if (lxb_html_document_parse(d->document, (const lxb_char_t *)text, len) != LXB_STATUS_OK)
        return luaL_error(L, "html.parse: out of memory");
    lua_getfenv(L, -1);
    push_node(L, -1, lxb_dom_interface_node(d->document));
    return 1;
}

/* Parses `html` as the content of a new `tag` element of `d` and returns
 * the element holding the parsed nodes (lexbor's fragment algorithm). */
static lxb_dom_node_t *parse_fragment(lua_State *L, Document *d, const char *tag, const char *html, size_t len) {
    lxb_dom_element_t *context = lxb_dom_document_create_element(lxb_dom_interface_document(d->document),
                                                                 (const lxb_char_t *)tag, strlen(tag), NULL);
    if (!context)
        luaL_error(L, "html: unknown context %s", tag);
    lxb_dom_node_t *root = lxb_html_document_parse_fragment(d->document, context, (const lxb_char_t *)html, len);
    if (!root)
        luaL_error(L, "html: out of memory");
    return root;
}

/* core.fragment(text, context) -> list of nodes (detached, in a new
 * document) */
static int c_fragment(lua_State *L) {
    size_t len;
    const char *text = check_text(L, 1, &len);
    const char *context = luaL_optstring(L, 2, "body");
    Document *d = new_document(L);
    int doc = lua_gettop(L);
    lxb_dom_node_t *root = parse_fragment(L, d, context, text, len);
    lua_getfenv(L, doc);
    int env = lua_gettop(L);
    lua_newtable(L);
    int i = 0;
    lxb_dom_node_t *child = root->first_child;
    while (child) {
        lxb_dom_node_t *next = child->next;
        lxb_dom_node_remove(child);
        push_node(L, env, child);
        lua_rawseti(L, -2, ++i);
        child = next;
    }
    return 1;
}

/* core.unescape(s): the text of `s` parsed as a <textarea>'s content
 * (character references decoded, markup kept as text). */
static int c_unescape(lua_State *L) {
    size_t len;
    const char *text = check_text(L, 1, &len);
    Document *d = new_document(L);
    lxb_dom_node_t *root = parse_fragment(L, d, "textarea", text, len);
    size_t out_len;
    lxb_char_t *out = lxb_dom_node_text_content(root, &out_len);
    lua_pushlstring(L, out ? (const char *)out : "", out ? out_len : 0);
    if (out)
        lxb_dom_document_destroy_text(lxb_dom_interface_document(d->document), out);
    return 1;
}

/* --- reading nodes ---------------------------------------------------------- */

static const char *type_name(lxb_dom_node_type_t type) {
    switch (type) {
    case LXB_DOM_NODE_TYPE_ELEMENT: return "element";
    case LXB_DOM_NODE_TYPE_TEXT: return "text";
    case LXB_DOM_NODE_TYPE_COMMENT: return "comment";
    case LXB_DOM_NODE_TYPE_DOCUMENT: return "document";
    case LXB_DOM_NODE_TYPE_DOCUMENT_TYPE: return "doctype";
    case LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT: return "fragment";
    case LXB_DOM_NODE_TYPE_CDATA_SECTION: return "cdata";
    case LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION: return "processing_instruction";
    default: return "other";
    }
}

static const char *namespace_name(lxb_ns_id_t ns) {
    switch (ns) {
    case LXB_NS_HTML: return "html";
    case LXB_NS_SVG: return "svg";
    case LXB_NS_MATH: return "math";
    case LXB_NS_XLINK: return "xlink";
    case LXB_NS_XML: return "xml";
    case LXB_NS_XMLNS: return "xmlns";
    default: return NULL;
    }
}

/* node:info() -> type, tag, namespace */
static int n_info(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    lua_pushstring(L, type_name(node->type));
    if (node->type == LXB_DOM_NODE_TYPE_ELEMENT) {
        size_t len;
        const lxb_char_t *name = lxb_dom_element_qualified_name(lxb_dom_interface_element(node), &len);
        lua_pushlstring(L, (const char *)name, len);
        const char *ns = namespace_name(node->ns);
        if (ns)
            lua_pushstring(L, ns);
        else
            lua_pushnil(L);
        return 3;
    }
    return 1;
}

/* node:doctype() -> name, public id, system id (doctype nodes) */
static int n_doctype(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    if (node->type != LXB_DOM_NODE_TYPE_DOCUMENT_TYPE)
        return 0;
    lxb_dom_document_type_t *dt = lxb_dom_interface_document_type(node);
    size_t len;
    const lxb_char_t *s = lxb_dom_document_type_name(dt, &len);
    lua_pushlstring(L, s ? (const char *)s : "", s ? len : 0);
    s = lxb_dom_document_type_public_id(dt, &len);
    lua_pushlstring(L, s ? (const char *)s : "", s ? len : 0);
    s = lxb_dom_document_type_system_id(dt, &len);
    lua_pushlstring(L, s ? (const char *)s : "", s ? len : 0);
    return 3;
}

static lxb_dom_element_t *check_element(lua_State *L, int index) {
    lxb_dom_node_t *node = check_node(L, index)->node;
    if (node->type != LXB_DOM_NODE_TYPE_ELEMENT)
        luaL_error(L, "html: the node is not an element");
    return lxb_dom_interface_element(node);
}

static int n_attr(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    size_t name_len, len;
    const char *name = check_text(L, 2, &name_len);
    if (node->type != LXB_DOM_NODE_TYPE_ELEMENT)
        return 0;
    const lxb_char_t *value = lxb_dom_element_get_attribute(lxb_dom_interface_element(node),
                                                            (const lxb_char_t *)name, name_len, &len);
    if (!value)
        return 0;
    lua_pushlstring(L, (const char *)value, len);
    return 1;
}

/* node:attrs() -> {name = value} (qualified names, as written) */
static int n_attrs(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    lua_newtable(L);
    if (node->type != LXB_DOM_NODE_TYPE_ELEMENT)
        return 1;
    for (lxb_dom_attr_t *a = lxb_dom_element_first_attribute(lxb_dom_interface_element(node)); a;
         a = lxb_dom_element_next_attribute(a)) {
        size_t name_len, value_len;
        const lxb_char_t *name = lxb_dom_attr_qualified_name(a, &name_len);
        const lxb_char_t *value = lxb_dom_attr_value(a, &value_len);
        lua_pushlstring(L, (const char *)name, name_len);
        lua_pushlstring(L, value ? (const char *)value : "", value ? value_len : 0);
        lua_rawset(L, -3);
    }
    return 1;
}

/* node:text() -> the text content (a document's: its element's) */
static int n_text(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT)
        node = lxb_dom_interface_node(lxb_dom_document_element(lxb_dom_interface_document(node)));
    if (!node) {
        lua_pushliteral(L, "");
        return 1;
    }
    size_t len;
    lxb_char_t *text = lxb_dom_node_text_content(node, &len);
    lua_pushlstring(L, text ? (const char *)text : "", text ? len : 0);
    if (text)
        lxb_dom_document_destroy_text(node->owner_document, text);
    return 1;
}

/* node:html(inner) -> serialized outer (or inner) HTML */
static int n_html(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    int inner = lua_toboolean(L, 2);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    lxb_status_t status = inner || node->type == LXB_DOM_NODE_TYPE_DOCUMENT
                              ? lxb_html_serialize_deep_cb(node, add_to_buffer, &b)
                              : lxb_html_serialize_tree_cb(node, add_to_buffer, &b);
    if (status != LXB_STATUS_OK)
        return luaL_error(L, "html: serialization failed");
    luaL_pushresult(&b);
    return 1;
}

/* node:children() -> list of child nodes */
static int n_children(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    node_document(L, 1);
    int env = lua_gettop(L);
    lua_newtable(L);
    int i = 0;
    for (lxb_dom_node_t *c = node->first_child; c; c = c->next) {
        push_node(L, env, c);
        lua_rawseti(L, -2, ++i);
    }
    return 1;
}

static int relative(lua_State *L, int which) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    node_document(L, 1);
    lxb_dom_node_t *other = which == 0 ? node->parent : which == 1 ? node->next : node->prev;
    push_node(L, -1, other);
    return 1;
}

static int n_parent(lua_State *L) {
    return relative(L, 0);
}

static int n_next(lua_State *L) {
    return relative(L, 1);
}

static int n_previous(lua_State *L) {
    return relative(L, 2);
}

/* --- selectors -------------------------------------------------------------- */

typedef struct {
    lua_State *L;
    int env, list, count, first;
} Found;

static lxb_status_t found(lxb_dom_node_t *node, lxb_css_selector_specificity_t spec, void *ctx) {
    (void)spec;
    Found *f = (Found *)ctx;
    push_node(f->L, f->env, node);
    lua_rawseti(f->L, f->list, ++f->count);
    return f->first ? LXB_STATUS_STOP : LXB_STATUS_OK;
}

/* node:select(css, first) -> list of matching descendants (document
 * order, no duplicates); an invalid selector raises */
static int n_select(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    size_t len;
    const char *css = check_text(L, 2, &len);
    int first = lua_toboolean(L, 3);
    Document *d = node_document(L, 1);
    int env = lua_gettop(L);
    if (!d->css) {
        d->css = lxb_css_parser_create();
        if (!d->css || lxb_css_parser_init(d->css, NULL) != LXB_STATUS_OK)
            return luaL_error(L, "html: out of memory");
    }
    if (!d->selectors) {
        d->selectors = lxb_selectors_create();
        if (!d->selectors || lxb_selectors_init(d->selectors) != LXB_STATUS_OK)
            return luaL_error(L, "html: out of memory");
        lxb_selectors_opt_set(d->selectors, LXB_SELECTORS_OPT_MATCH_FIRST);
    }
    /* Lists go back to the parser's memory pool after each search
     * (destroy_chain); destroy_memory would free the pool itself. */
    lxb_css_parser_clean(d->css);
    lxb_css_selector_list_t *list = lxb_css_selectors_parse(d->css, (const lxb_char_t *)css, len);
    if (d->css->status != LXB_STATUS_OK || !list) {
        if (list)
            lxb_css_selector_list_destroy_chain(list);
        return luaL_error(L, "html: invalid selector %s", css);
    }
    lua_newtable(L);
    Found f = {L, env, lua_gettop(L), 0, first};
    lxb_status_t status = lxb_selectors_find(d->selectors, node, list, found, &f);
    /* A search stopped early (select_one) leaves the engine mid-way. */
    lxb_selectors_clean(d->selectors);
    lxb_css_selector_list_destroy_chain(list);
    if (status != LXB_STATUS_OK && status != LXB_STATUS_STOP)
        return luaL_error(L, "html: selector search failed");
    return 1;
}

/* --- changes ---------------------------------------------------------------- */

static int n_set_attr(lua_State *L) {
    lxb_dom_element_t *el = check_element(L, 1);
    size_t nl, vl;
    const char *name = check_text(L, 2, &nl);
    const char *value = check_text(L, 3, &vl);
    if (!lxb_dom_element_set_attribute(el, (const lxb_char_t *)name, nl, (const lxb_char_t *)value, vl))
        return luaL_error(L, "html: cannot set attribute %s", name);
    lua_settop(L, 1);
    return 1;
}

static int n_remove_attr(lua_State *L) {
    lxb_dom_element_t *el = check_element(L, 1);
    size_t nl;
    const char *name = check_text(L, 2, &nl);
    lxb_dom_element_remove_attribute(el, (const lxb_char_t *)name, nl);
    lua_settop(L, 1);
    return 1;
}

/* Detaches every child of `node` (they stay valid, in the arena). */
static void detach_children(lxb_dom_node_t *node) {
    while (node->first_child)
        lxb_dom_node_remove(node->first_child);
}

static int n_set_text(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    size_t len;
    const char *text = check_text(L, 2, &len);
    if (node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_COMMENT) {
        if (lxb_dom_node_text_content_set(node, (const lxb_char_t *)text, len) != LXB_STATUS_OK)
            return luaL_error(L, "html: out of memory");
    } else {
        detach_children(node);
        if (len) {
            lxb_dom_text_t *t = lxb_dom_document_create_text_node(node->owner_document, (const lxb_char_t *)text, len);
            if (!t)
                return luaL_error(L, "html: out of memory");
            lxb_dom_node_insert_child(node, lxb_dom_interface_node(t));
        }
    }
    lua_settop(L, 1);
    return 1;
}

/* The nodes `html` parses to as the content of an element like `context`
 * (in `context`'s document), in a temporary element whose children the
 * caller moves. */
static lxb_dom_node_t *parse_in(lua_State *L, lxb_dom_node_t *context, const char *html, size_t len) {
    const char *tag = "body";
    char name[64];
    if (context && context->type == LXB_DOM_NODE_TYPE_ELEMENT) {
        size_t n;
        const lxb_char_t *q = lxb_dom_element_qualified_name(lxb_dom_interface_element(context), &n);
        if (n < sizeof name) {
            memcpy(name, q, n);
            name[n] = 0;
            tag = name;
        }
    }
    lxb_dom_element_t *temp = lxb_dom_document_create_element(context->owner_document, (const lxb_char_t *)tag,
                                                              strlen(tag), NULL);
    if (!temp || !lxb_html_element_inner_html_set(lxb_html_interface_element(temp), (const lxb_char_t *)html, len))
        luaL_error(L, "html: cannot parse the HTML");
    return lxb_dom_interface_node(temp);
}

static int n_set_inner_html(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    size_t len;
    const char *html = check_text(L, 2, &len);
    lxb_dom_node_t *temp = parse_in(L, node, html, len);
    detach_children(node);
    while (temp->first_child) {
        lxb_dom_node_t *c = temp->first_child;
        lxb_dom_node_remove(c);
        lxb_dom_node_insert_child(node, c);
    }
    lua_settop(L, 1);
    return 1;
}

enum { APPEND, PREPEND, BEFORE, AFTER, REPLACE };

/* Inserts `c` relative to `target`. */
static void place(lxb_dom_node_t *target, lxb_dom_node_t *c, int where) {
    switch (where) {
    case APPEND: lxb_dom_node_insert_child(target, c); break;
    case PREPEND:
        if (target->first_child)
            lxb_dom_node_insert_before(target->first_child, c);
        else
            lxb_dom_node_insert_child(target, c);
        break;
    case BEFORE:
    case REPLACE: lxb_dom_node_insert_before(target, c); break;
    case AFTER: lxb_dom_node_insert_after(target, c); break;
    }
}

/* node:insert(where, x): x is HTML text or a node of the same document */
static int n_insert(lua_State *L) {
    static const char *const places[] = {"append", "prepend", "before", "after", "replace", NULL};
    lxb_dom_node_t *target = check_node(L, 1)->node;
    int where = luaL_checkoption(L, 2, NULL, places);
    if ((where == BEFORE || where == AFTER || where == REPLACE) && !target->parent)
        return luaL_error(L, "html: the node has no parent");
    if (lua_type(L, 3) == LUA_TSTRING) {
        size_t len;
        const char *html = lua_tolstring(L, 3, &len);
        lxb_dom_node_t *context = where == APPEND || where == PREPEND ? target : target->parent;
        lxb_dom_node_t *temp = parse_in(L, context, html, len);
        if (where == AFTER) { /* keep the order: insert from the last */
            while (temp->last_child) {
                lxb_dom_node_t *c = temp->last_child;
                lxb_dom_node_remove(c);
                place(target, c, AFTER);
            }
        } else if (where == PREPEND) {
            lxb_dom_node_t *anchor = target->first_child;
            while (temp->first_child) {
                lxb_dom_node_t *c = temp->first_child;
                lxb_dom_node_remove(c);
                if (anchor)
                    lxb_dom_node_insert_before(anchor, c);
                else
                    lxb_dom_node_insert_child(target, c);
            }
        } else {
            while (temp->first_child) {
                lxb_dom_node_t *c = temp->first_child;
                lxb_dom_node_remove(c);
                place(target, c, where);
            }
        }
    } else {
        lxb_dom_node_t *c = check_node(L, 3)->node;
        if (c->owner_document != target->owner_document)
            return luaL_error(L, "html: the node belongs to another document");
        for (lxb_dom_node_t *p = target; p; p = p->parent)
            if (p == c)
                return luaL_error(L, "html: cannot insert a node into itself");
        lxb_dom_node_remove(c);
        place(target, c, where);
    }
    if (where == REPLACE)
        lxb_dom_node_remove(target);
    lua_settop(L, 1);
    return 1;
}

static int n_remove(lua_State *L) {
    lxb_dom_node_t *node = check_node(L, 1)->node;
    if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT)
        return luaL_error(L, "html: a document cannot be removed");
    lxb_dom_node_remove(node);
    lua_settop(L, 1);
    return 1;
}

int luaopen_std_html_native(lua_State *L) {
    static const luaL_Reg node_methods[] = {
        {"info", n_info},         {"doctype", n_doctype},       {"attr", n_attr},
        {"attrs", n_attrs},       {"text", n_text},             {"html", n_html},
        {"children", n_children}, {"parent", n_parent},         {"next", n_next},
        {"previous", n_previous}, {"select", n_select},         {"set_attr", n_set_attr},
        {"remove_attr", n_remove_attr}, {"set_text", n_set_text}, {"set_inner_html", n_set_inner_html},
        {"insert", n_insert},     {"remove", n_remove},         {NULL, NULL},
    };
    static const luaL_Reg functions[] = {
        {"parse", c_parse}, {"fragment", c_fragment}, {"unescape", c_unescape}, {NULL, NULL},
    };
    luaL_newmetatable(L, DOCUMENT_META);
    lua_pushcfunction(L, document_gc);
    lua_setfield(L, -2, "__gc");
    lua_pop(L, 1);
    luaL_newmetatable(L, NODE_META);
    lua_newtable(L);
    luaL_register(L, NULL, node_methods);
    lua_setfield(L, -2, "methods"); /* html.lua builds the node API on these */
    lua_pop(L, 1);
    lua_newtable(L);
    luaL_register(L, NULL, functions);
    luaL_getmetatable(L, NODE_META);
    lua_setfield(L, -2, "node_metatable");
    return 1;
}

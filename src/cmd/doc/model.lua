-- luna doc's model (internals/specs/luna-doc.md): what a project documents, as
-- every output (terminal, site, Markdown, JSON) reads it. LuaLS gives the
-- values, types and lines (src/luals/doc.lua, through luals.doc); here
-- the comments are read from the files (luna.cmd.doc.comments), modules
-- get their names as `luna run` finds them, private things are marked,
-- names are indexed, and `` [`name`] `` links are resolved.
local fs = require("@std.fs")
local comments = require("luna.cmd.doc.comments")

local model = {}

-- The model's version (`--format json` gives it as it is).
model.VERSION = 1

-- A path relative to `root`.
local function relative(root, file)
  if file:sub(1, #root + 1) == root .. "/" then return file:sub(#root + 2) end
  return file
end

-- Lines of a file, read once.
local function lines_reader()
  local cache = {}
  return function(file)
    local lines = cache[file]
    if not lines then
      lines = {}
      for line in ((fs.read(file) or "") .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = (line:gsub("\r$", "")) end
      cache[file] = lines
    end
    return lines
  end
end

---A module's name from its file: relative to the deepest of `dirs` that
---holds it (where `require` finds modules: the entry's directory and its
---lib/), `/` as `.`; nil for a file under none of them.
---@param file string relative to the root
---@param dirs string[] relative to the root ("" for the root)
---@return string?
function model.module_name(file, dirs)
  if not file:match("%.lua$") then return nil end
  local best
  for _, dir in ipairs(dirs) do
    local prefix = dir == "" and "" or dir .. "/"
    if file:sub(1, #prefix) == prefix and (not best or #dir > #best) then best = dir end
  end
  if not best then return nil end
  local prefix = best == "" and "" or best .. "/"
  return (file:sub(#prefix + 1, -5):gsub("/", "."))
end

-- What marks a table as a JSON array (LuaLS's report comes from JSON): the
-- one metatable the model may hold, `A{…}` in its source.
local array_meta = getmetatable(require("@std.json").array())

-- A model as Lua source, data only: strings, numbers, booleans and tables
-- that form a tree (a table met twice, a cycle or a function is no data:
-- nil, and the model is not cached).
local function dump(value)
  local out, n, seen = {}, 0, {}
  local function put(text)
    n = n + 1
    out[n] = text
  end
  local function write(v)
    local kind = type(v)
    if kind == "string" then
      put(string.format("%q", v))
    elseif kind == "number" then
      if v ~= v or v == math.huge or v == -math.huge then error("number") end
      put(string.format("%.17g", v))
    elseif kind == "boolean" then
      put(tostring(v))
    elseif kind == "table" then
      local meta = getmetatable(v)
      if seen[v] or (meta and meta ~= array_meta) then error("shared") end
      seen[v] = true
      put(meta and "A{" or "{")
      local count = #v
      for i = 1, count do
        write(v[i])
        put(",")
      end
      for k, item in pairs(v) do
        if not (type(k) == "number" and k >= 1 and k <= count and k % 1 == 0) then
          put("[")
          write(k)
          put("]=")
          write(item)
          put(",")
        end
      end
      put("}")
    else
      error(kind)
    end
  end
  if not pcall(write, value) then return nil end
  return "local A = ...\nreturn " .. table.concat(out)
end

-- A model read back from `text` (`dump`'s): with no environment, so it can
-- only build values; nil for anything else.
local function undump(text)
  if text:byte(1) == 27 then return nil end
  local chunk = loadstring(text, "=model")
  if not chunk then return nil end
  setfenv(chunk, {})
  local ok, value = pcall(chunk, require("@std.json").array)
  if ok and type(value) == "table" then return value end
  return nil
end

---The model of the directory `dir` as LuaLS reports it
---(`luals.doc(dir, luals_opts)`), built by `model.from_raw(raw, from_opts)`
---and kept in luna's cache beside LuaLS's report. Its key holds the
---report's own (luna, LuaLS, settings and every file's content), what
---`from_opts` and `tag` say (the options of the model that are not
---`luals_opts`, as a text) and the model's version. A missing,
---corrupt or stale entry is rebuilt without a word, and a model that
---is not data is simply not stored.
---@param dir string
---@param luals_opts table
---@param from_opts table
---@param tag string
---@return table? model
---@return string? message
---@return string? code
function model.cached(dir, luals_opts, from_opts, tag)
  local luals = require("luna.cmd.lib.luals")
  local key = luals.doc_key(dir, luals_opts)
  local path, store
  if key then
    local parts = { key, tag, tostring(model.VERSION), from_opts.root, table.concat(from_opts.dirs or {}, "\1"),
      from_opts.entry or "", table.concat(from_opts.exclude or {}, "\1") }
    path, store = luals.model_file(require("luna.internal").sha256(table.concat(parts, "\0")))
  end
  local text = path and fs.read(path)
  local hit = text and undump(text)
  if hit and hit.model == model.VERSION and hit.root == from_opts.root and type(hit.modules) == "table"
    and type(hit.types) == "table" then
    model.index(hit)
    return hit
  end
  local raw, err = luals.doc(dir, luals_opts)
  if not raw then return nil, err, "E0002" end
  local built = model.from_raw(raw, from_opts)
  -- The index of names shares its entries between aliases: it is made
  -- again on a hit (`model.index`), not stored.
  local names = built.names
  built.names = nil
  local source = store and dump(built)
  built.names = names
  if source then store(source) end
  return built
end

---The model of a project (`project`, a loaded Luna.toml) or of a
---directory without one (`dir`): LuaLS with luna lint's settings, then
---model.from_raw. nil and a message (and a code) when LuaLS cannot run.
---`files` (absolute paths under the root) keep only those files' modules.
---@param opts {project?: table, dir?: string, files?: string[], language?: string, timeout?: number}
---@return table? model
---@return string? message
---@return string? code
function model.build(opts)
  local project = opts.project
  local root = project and project.root or fs.realpath(opts.dir or ".")
  if not root then
    return nil, require("luna.cmd.lib.i18n")("cannot read {path}", { path = tostring(opts.dir) }), "E0001"
  end
  local entry = project and project.build and project.build.entry or nil
  local entry_dir = entry and (entry:match("^(.*)/[^/]*$") or "") or ""
  local dirs = { entry_dir, entry_dir == "" and "lib" or entry_dir .. "/lib" }
  local options = require("luna.cmd.lint.engine").luals_options(
    { levels = {}, project = project, language = opts.language }, root)
  options.timeout = opts.timeout
  -- `files` (absolute): only these files are documented, named as their
  -- module when `require` finds them, else by their path. The model is
  -- built whole first, so a link to another module still resolves.
  local wanted
  for _, file in ipairs(opts.files or {}) do
    wanted = wanted or {}
    wanted[file] = true
  end
  local function module_name(file)
    local name = model.module_name(file, dirs)
    if name or not wanted[root .. "/" .. file] then return name end
    return (file:gsub("%.lua$", ""):gsub("/", "."))
  end
  local names = {}
  for file in pairs(wanted or {}) do names[#names + 1] = file end
  table.sort(names)
  local m, err, code = model.cached(root, options, {
    root = root,
    dirs = dirs,
    entry = entry,
    exclude = not wanted and project and project.doc.exclude or nil,
    module_name = wanted and module_name or nil,
  }, "project\0" .. table.concat(names, "\1"))
  if not m then return nil, err, code end
  if wanted then model.restrict(m, wanted) end
  -- The language of the documentation, which the headings luna adds follow (not luna's own: decision 48).
  m.language = project and project.doc and project.doc.language or "en"
  return m
end

---Keeps of a model only what the `files` (absolute paths, a set) define:
---their modules and the types they declare. The index of names stays the
---whole model's, so links to the rest still resolve (`model.index` again
---for a site that has no page for them).
---@param m table
---@param files table<string, boolean>
function model.restrict(m, files)
  local function keep(list, file_of)
    for i = #list, 1, -1 do
      if not files[m.root .. "/" .. file_of(list[i])] then table.remove(list, i) end
    end
  end
  keep(m.modules, function(mod) return mod.file end)
  keep(m.types, function(ty) return ty.file end)
  local left = {}
  for _, ty in ipairs(m.types) do left[ty.name] = true end
  for _, mod in ipairs(m.modules) do
    for i = #mod.types, 1, -1 do
      if not left[mod.types[i]] then table.remove(mod.types, i) end
    end
  end
end

-- Whether a name is private: `_name` (not a metamethod), or marked.
local function is_private(name, raw_visible, doc)
  if doc.visibility == "private" or doc.visibility == "package" or doc.visibility == "protected" then return true end
  if raw_visible and raw_visible ~= "public" then return true end
  return type(name) == "string" and name:match("^_") ~= nil and not name:match("^__")
end

-- A metamethod's name.
local function is_metamethod(name)
  return type(name) == "string" and name:match("^__%l") ~= nil
end

-- The metamethods a user relies on (operators and behaviours): they are
-- counted by `--coverage` and wanted by `missing-doc`. The others
-- (`__index`, `__newindex`, `__gc`, `__mode`, `__metatable`…) are
-- implementation (src/luals/lint.lua keeps the same list).
model.USED_METAMETHODS = {}
for name in
([[__eq __lt __le __tostring __call __len __concat __unm __add __sub __mul __div __mod __pow __idiv __band __bor
  __bxor __shl __shr __bnot __pairs]]):gmatch("%S+")
do
  model.USED_METAMETHODS[name] = true
end

-- LuaLS's label without its "(method) " prefix.
local function clean_label(label)
  return label and (label:gsub("^%(method%) ", ""))
end

-- A signature: LuaLS's types, the comment's names and descriptions, under
-- the name it is documented by (`path`): a method's `self` and a
-- `__call`'s first argument (the table called) are not parameters.
local function signature(func, doc, path, how)
  if not func then return nil end
  local params = {}
  for i, a in ipairs(func.args or {}) do
    if not ((how == "method" and a.name == "self") or (how == "call" and i == 1)) then
      local d = doc.params[a.name] or {}
      params[#params + 1] = {
        name = a.name,
        type = a.type,
        doc = d.doc,
        optional = d.optional or (a.type or ""):match("%?$") ~= nil,
      }
    end
  end
  local returns = {}
  for i, r in ipairs(func.returns or {}) do
    local d = doc.returns[i] or {}
    returns[i] = { type = r.type, name = d.name, doc = d.doc }
  end
  -- LuaLS's label from its parameters on: `(x: integer)\n  -> string`.
  -- (LuaLS's label of a `__call`, as a method's, has no first argument.)
  local rest = (clean_label(func.label) or ""):match("^[^(]*(%(.*)$") or "()"
  return {
    label = (how == "method" and "" or "function ") .. path .. rest,
    params = params,
    returns = returns,
    async = func.async or doc.async or nil,
    nodiscard = doc.nodiscard or nil,
    overloads = #doc.overloads > 0 and doc.overloads or nil,
  }
end

-- What an item's comment gives the item.
local function apply_doc(item, doc)
  item.doc = doc.prose
  item.summary = comments.summary(doc.prose)
  item.since = doc.since
  item.keywords = #doc.keywords > 0 and doc.keywords or nil
  item.see = #doc.see > 0 and doc.see or nil
  item.examples = #doc.examples > 0 and doc.examples or nil
  item.version = doc.version
  item.generics = doc.generics and #doc.generics > 0 and doc.generics or nil
  item.operators = doc.operators and #doc.operators > 0 and doc.operators or nil
  if doc.deprecated then item.deprecated = doc.deprecated end
end

---A module's docs without their `# Topics` section, and its groups
---(`{title, names}`: each `##` heading and the `` [`name`] `` of its
---list), or nil when it has none (internals/specs/luna-doc.md, Topics).
---@param doc string
---@return string doc
---@return {title: string, names: string[]}[]? topics
function model.topics(doc)
  local kept, topics, inside, fenced = {}, nil, false, false
  for line in ((doc or "") .. "\n"):gmatch("([^\n]*)\n") do
    if line:match("^%s*```") then fenced = not fenced end
    local level, title = line:match("^(#+)%s+(.-)%s*$")
    if fenced then level = nil end
    if level == "#" then inside = title == "Topics" end
    if level == "#" and inside then
      topics = topics or {}
    elseif inside then
      if level == "##" then
        topics[#topics + 1] = { title = title, names = {} }
      elseif topics[#topics] then
        local name = line:match("^%s*[-*]%s+%[`([^`%]]+)`%]")
        if name then table.insert(topics[#topics].names, name) end
      end
    else
      kept[#kept + 1] = line
    end
  end
  return (table.concat(kept, "\n"):gsub("%s+$", "")), topics
end

-- The lines a comment block spans in its file (`{first, last}`), for the
-- doctests; nil without a block.
local function span(block, first)
  if not block or #block == 0 then return nil end
  return { first, first + #block - 1 }
end

-- The parts of `text` split at its top-level commas (brackets, braces,
-- parentheses and angle brackets nest).
local function top_level(text)
  local parts, depth, start = {}, 0, 1
  for i = 1, #text do
    local c = text:sub(i, i)
    if c == "(" or c == "{" or c == "[" or c == "<" then
      depth = depth + 1
    elseif c == ")" or c == "}" or c == "]" or c == ">" then
      depth = depth - 1
    elseif c == "," and depth == 0 then
      parts[#parts + 1] = text:sub(start, i - 1)
      start = i + 1
    end
  end
  parts[#parts + 1] = text:sub(start)
  for i, part in ipairs(parts) do parts[i] = part:gsub("^%s+", ""):gsub("%s+$", "") end
  if #parts == 1 and parts[1] == "" then return {} end
  return parts
end

---A function type (`fun(data: string, opts?: {level: integer}): string`)
---as the raw model's function (`{args, returns, label}`), or nil when
---`text` is no such type.
---@param text string?
---@return table?
function model.fun_type(text)
  if type(text) ~= "string" or not text:match("^fun%(") then return nil end
  local depth, close = 0, nil
  for i = 4, #text do
    local c = text:sub(i, i)
    if c == "(" or c == "{" or c == "[" or c == "<" then depth = depth + 1 end
    if c == ")" or c == "}" or c == "]" or c == ">" then depth = depth - 1 end
    if depth == 0 then
      close = i
      break
    end
  end
  if not close then return nil end
  local args, returns = {}, {}
  for _, part in ipairs(top_level(text:sub(5, close - 1))) do
    local name, optional, kind = part:match("^([%a_][%w_]*)(%??)%s*:%s*(.+)$")
    if not name then name, optional, kind = part:match("^(%.%.%.)(%??)%s*:?%s*(.*)$") end
    if name then
      args[#args + 1] = {
        name = name,
        type = (kind ~= "" and kind or "any") .. (optional == "?" and "?" or ""),
        shown = name .. optional .. ": " .. (kind ~= "" and kind or "any"),
      }
    end
  end
  local rest = text:sub(close + 1):match("^%s*:%s*(.+)$")
  for _, part in ipairs(rest and top_level(rest) or {}) do returns[#returns + 1] = { type = part } end
  local shown = {}
  for i, a in ipairs(args) do
    shown[i] = a.shown
    a.shown = nil
  end
  local out = {}
  for i, r in ipairs(returns) do out[i] = r.type end
  return {
    args = args,
    returns = returns,
    label = "function (" .. table.concat(shown, ", ") .. ")" .. (#out > 0 and "\n  -> " .. table.concat(out, ", ") or ""),
  }
end

-- An item of a module or a type, from a raw field.
local function item_of(field, owner, sep, root, lines_of, own_class)
  local file = field.file
  local lines = lines_of(file)
  local block, first = comments.block(lines, field.line or 1)
  -- The comment above a line that does not define this name is another
  -- thing's: `function M.sub.run()` for `sub`, a one-line method that
  -- sets `self.n` for `n`.
  local text = lines[field.line or 1] or ""
  local name = tostring(field.name):gsub("%p", "%%%0")
  local defines = text:find("%f[%w_]" .. name .. "%s*=") or text:find("function%s+[%w_.:]*%f[%w_]" .. name .. "%s*%(")
    or text:find("%[%s*[\"']" .. name .. "[\"']%s*%]%s*=")
  if not field.func and text:match("^%s*local%s+function") or not field.func and text:match("^%s*function") then
    defines = nil
  end
  if not defines and field.kind ~= "doc.field" then block, first = {}, field.line or 1 end
  if #block == 0 and field.func and field.func.line and field.func.line ~= field.line then
    -- `M.twice = helper`: the comment of `local function helper`.
    block, first = comments.block(lines, field.func.line)
  end
  local doc = comments.parse(block)
  -- A `---@field`'s docs are the rest of its line, then the prose lines
  -- right above it (after the class's other annotations): a native
  -- object's method gets its examples there.
  local field_lines
  if field.kind == "doc.field" then
    local prose = {}
    local i = (field.line or 1) - 1
    while i >= 1 do
      local t = comments.text(lines[i] or "")
      if not t or t:match("^@") or not (lines[i]):match("^%s*%-%-%-") then break end
      table.insert(prose, 1, t)
      i = i - 1
    end
    while prose[1] == "" do
      table.remove(prose, 1)
      i = i + 1
    end
    local inline = field.doc or ""
    if #prose > 0 then
      field_lines = span(prose, i + 1)
      if inline ~= "" then
        table.insert(prose, 1, "")
        table.insert(prose, 1, inline)
      end
      doc = comments.parse(prose)
    else
      doc = comments.parse({ inline })
    end
  end
  -- A value or field typed `fun(...)` is a function (one whose first
  -- parameter is `self`, a method).
  local func = field.func
  if not func then
    func = model.fun_type(field.type)
    if func and func.args[1] and func.args[1].name == "self" then
      field = setmetatable({ kind = "setmethod" }, { __index = field })
      func.label = func.label:gsub("%(self: [^,)]*,? ?", "(", 1)
    end
  end
  local kind = func and (field.kind == "setmethod" and "method" or "function")
    or (field.kind == "doc.field" and "field" or "value")
  local path = owner .. (kind == "method" and ":" or sep) .. tostring(field.name)
  local item = {
    name = field.name,
    path = path,
    kind = kind,
    file = relative(root, file),
    line = field.line,
    type = not func and field.type or nil,
    signature = signature(func, doc, path, kind),
    private = is_private(field.name, field.visible, doc) or nil,
    deprecated = field.deprecated or nil,
    doc_lines = field.kind ~= "doc.field" and span(block, first) or field_lines,
    reexport = field.reexport,
    -- Declared by a `---@field` (not a definition): a function there
    -- that takes no `self` is a callback an options table holds.
    field = field.kind == "doc.field" or nil,
  }
  apply_doc(item, doc)
  if field.owner and own_class and field.owner ~= own_class then item.from = field.owner end
  return item
end

-- Items sorted by name.
-- Sorted by name, each path once: a module's class and its table (and a
-- field set in several places) give the same item more than once; the
-- first with docs is kept.
local function sort_items(list)
  local first, keep = {}, {}
  for _, item in ipairs(list) do
    local had = first[item.path]
    if not had then
      first[item.path] = item
      keep[#keep + 1] = item
    elseif (had.doc or "") == "" and (item.doc or "") ~= "" then
      for i, k in ipairs(keep) do
        if k == had then keep[i] = item end
      end
      first[item.path] = item
    end
  end
  for i = #list, 1, -1 do list[i] = nil end
  for i, item in ipairs(keep) do list[i] = item end
  -- (By path: a nested table's items follow it, `M.x` and `M:x` never tie.)
  table.sort(list, function(a, b) return tostring(a.path or a.name) < tostring(b.path or b.name) end)
end

-- A type of a module (a class, an alias, an enum).
local function type_of(raw, module_name, file, root, lines_of)
  local lines = lines_of(file)
  local block, first = comments.block(lines, raw.line or 1)
  -- The annotation's own line and the `---` lines after it (a class's
  -- `---@operator`s, an alias's `---|` lines) are its comment too.
  -- Prose after a `---@field` is the next field's (item_of): it is left
  -- out, and the type's lines end before it.
  local n, after_field, last = raw.line or 1, false, nil
  while lines[n] and lines[n]:match("^%s*%-%-%-") do
    local text = comments.text(lines[n]) or ""
    if text:match("^@field") then after_field = true end
    if after_field and not text:match("^@") then
      last = last or #block
    else
      block[#block + 1] = text
    end
    n = n + 1
  end
  local doc = comments.parse(block)
  if last then
    for i = #block, last + 1, -1 do block[i] = nil end
  end
  local t = {
    name = raw.name,
    kind = raw.kind,
    module = module_name,
    file = relative(root, file),
    line = raw.line,
    parents = raw.parents and #raw.parents > 0 and raw.parents or nil,
    alias = raw.type,
    doc_lines = span(block, first),
    fields = {},
    methods = {},
    metamethods = {},
  }
  apply_doc(t, doc)
  -- An alias's or an enum's values, each with its docs (the `# …` of an
  -- alias's line, the comment above an enum's field).
  if raw.values and #raw.values > 0 then
    t.values = {}
    for i, v in ipairs(raw.values) do
      local text = v.doc
      if not text and v.line and raw.kind == "enum" then
        local above = comments.block(lines, v.line)
        text = #above > 0 and comments.parse(above).prose or nil
      end
      t.values[i] = { name = v.name, value = v.value, doc = text and text ~= "" and text or nil }
    end
  end
  for _, field in ipairs(raw.members or {}) do
    if field.name ~= nil then
      local item = item_of(field, raw.name, ".", root, lines_of, raw.name)
      if is_metamethod(field.name) then
        -- `__index` set to the class itself only says it is a class.
        if not (field.name == "__index" and field.type == raw.name) then t.metamethods[#t.metamethods + 1] = item end
      elseif item.kind == "method" or item.kind == "function" then
        t.methods[#t.methods + 1] = item
      else
        t.fields[#t.fields + 1] = item
      end
    end
  end
  return t
end

-- The `` [`name`] `` and `[text](name)` links of a text that are no URL.
local function links_of(text)
  local found = {}
  for name in (text or ""):gmatch("%[`([^`%]]+)`%]") do found[#found + 1] = name end
  for target in (text or ""):gmatch("%]%(([^)%s]+)%)") do
    if not target:match("^%a[%w+.-]*:") and not target:match("^[#./]") then found[#found + 1] = target end
  end
  return found
end

---Builds the model from LuaLS's raw model (luals.doc's). `opts`:
---`root` (absolute), `dirs` (where modules are, relative to the root),
---`entry` (the program's file, relative), `exclude` ([doc]'s patterns),
---`module_name` (a function
---that names a file's module instead of model.module_name).
---@param raw table
---@param opts {root: string, dirs: string[], entry?: string, exclude?: string[], module_name?: fun(file: string): string?}
---@return table model `{model, modules, types, names}`
function model.from_raw(raw, opts)
  local root = opts.root
  local lines_of = lines_reader()
  -- `root` is for luna's own use (reading the files); --format json leaves
  -- it out, as an absolute path would break the same bytes everywhere.
  local out = { model = model.VERSION, modules = {}, types = {}, root = root }
  local seen_types = {}
  for _, rawmod in ipairs(raw.modules) do
    local file = relative(root, rawmod.file)
    local name = opts.module_name and opts.module_name(file) or model.module_name(file, opts.dirs)
    local is_entry = opts.entry and file == opts.entry
    if opts.exclude and require("luna.cmd.lib.exclude")(file, opts.exclude) then name, is_entry = nil, false end
    if name or is_entry then
      local lines = lines_of(rawmod.file)
      local mod = {
        name = is_entry and file or name,
        kind = is_entry and "program" or rawmod.kind,
        file = file,
        functions = {},
        values = {},
        metamethods = {},
        types = {},
      }
      local leading, leading_first, leading_last = comments.leading(lines)
      local mod_doc = comments.parse(leading or {})
      mod.doc_lines = leading and { leading_first, leading_last }
      local class
      for _, rt in ipairs(rawmod.types or {}) do
        local t = type_of(rt, mod.name, rawmod.file, root, lines_of)
        -- A class declared in two files is one type, the first one's.
        if not seen_types[t.name] then
          seen_types[t.name] = true
          out.types[#out.types + 1] = t
          mod.types[#mod.types + 1] = t.name
        end
        if rt.kind == "class" and rt.name == rawmod.type then class = rt.name end
      end
      if rawmod.call then
        -- A module that is a function (or callable): its comment is the
        -- function's.
        local block, first = comments.block(lines, rawmod.call.line or rawmod.line or 1)
        local doc = comments.parse(block)
        if #block > 0 and not leading then mod_doc, mod.doc_lines = doc, span(block, first) end
        mod.call = signature(rawmod.call, doc, name or file, rawmod.kind == "table" and "call" or "function")
      end
      apply_doc(mod, mod_doc)
      mod.doc, mod.topics = model.topics(mod.doc)
      -- A class named as its module (`---@class greet`, @std's
      -- `---@class std.fs`) is the module's table, not a type.
      local short = name and name:match("^@std%.(.+)$")
      if class and (class == name or (short and class == "std." .. short)) then
        for i = #out.types, 1, -1 do
          local ty = out.types[i]
          if ty.name == class and ty.module == mod.name then
            table.remove(out.types, i)
            for j = #mod.types, 1, -1 do
              if mod.types[j] == class then table.remove(mod.types, j) end
            end
            for _, list in ipairs({ ty.methods, ty.fields }) do
              for _, item in ipairs(list) do
                item.path = mod.name .. (item.kind == "method" and ":" or ".") .. tostring(item.name)
                if item.signature then
                  local label = item.signature.label
                  local prefix = label:match("^function ") and "function " or ""
                  item.signature.label = prefix .. item.path .. (label:match("^[^(]*(%(.*)$") or "()")
                end
                local into = (item.kind == "function" or item.kind == "method") and mod.functions or mod.values
                into[#into + 1] = item
              end
            end
            for _, item in ipairs(ty.metamethods) do mod.metamethods[#mod.metamethods + 1] = item end
            if mod.doc == "" then apply_doc(mod, { prose = ty.doc, keywords = {}, see = {}, examples = {} }) end
          end
        end
        class = nil
      end
      if class then
        mod.kind, mod.class = "class", class
      else
        -- A table's own fields are the module's items under its path
        -- (`m.sub.run`).
        local function add_field(field, owner, parent_private)
          if field.name == nil then return end
          local item = item_of(field, owner, ".", root, lines_of, nil)
          -- Private when any part of its path is: the members of a
          -- private table are private too.
          if parent_private then item.private = true end
          if is_metamethod(field.name) then
            mod.metamethods[#mod.metamethods + 1] = item
          elseif item.kind == "function" or item.kind == "method" then
            mod.functions[#mod.functions + 1] = item
          else
            mod.values[#mod.values + 1] = item
          end
          for _, child in ipairs(field.fields or {}) do add_field(child, item.path, item.private) end
        end
        for _, field in ipairs(rawmod.fields or {}) do add_field(field, mod.name) end
      end
      sort_items(mod.functions)
      sort_items(mod.values)
      sort_items(mod.metamethods)
      -- A value taken from another module is documented there; this one
      -- lists it (Re-exports).
      mod.reexports = {}
      for _, list in ipairs({ mod.functions, mod.values }) do
        for i = #list, 1, -1 do
          if list[i].reexport then table.insert(mod.reexports, 1, table.remove(list, i)) end
        end
      end
      sort_items(mod.reexports)
      -- A name seen as a function and as a value is a function.
      local is_function = {}
      for _, item in ipairs(mod.functions) do is_function[item.path] = true end
      for i = #mod.values, 1, -1 do
        if is_function[mod.values[i].path] then table.remove(mod.values, i) end
      end
      out.modules[#out.modules + 1] = mod
    end
  end
  table.sort(out.modules, function(a, b) return a.name < b.name end)
  table.sort(out.types, function(a, b) return a.name < b.name end)
  -- A member without docs takes its parent's (the nearest that has them),
  -- marked with where they come from.
  local by_name = {}
  for _, ty in ipairs(out.types) do by_name[ty.name] = ty end
  for _, ty in ipairs(out.types) do
    for _, list in ipairs({ ty.methods, ty.fields, ty.metamethods }) do
      for _, item in ipairs(list) do
        if (item.doc or "") == "" then
          local queue, seen = { unpack(ty.parents or {}) }, {}
          while #queue > 0 and item.doc == "" do
            local parent = by_name[table.remove(queue, 1)]
            if parent and not seen[parent] then
              seen[parent] = true
              for _, plist in ipairs({ parent.methods, parent.fields, parent.metamethods }) do
                for _, member in ipairs(plist) do
                  if member.name == item.name and (member.doc or "") ~= "" and item.doc == "" then
                    item.doc, item.summary, item.doc_from = member.doc, member.summary, parent.name
                  end
                end
              end
              for _, p in ipairs(parent.parents or {}) do queue[#queue + 1] = p end
            end
          end
        end
      end
    end
  end
  for _, t in ipairs(out.types) do
    sort_items(t.fields)
    sort_items(t.methods)
    sort_items(t.metamethods)
  end
  model.index(out)
  model.resolve_links(out)
  return out
end

---The model of @std, from the library installed with LuaLS (every
---module's annotated Lua, `---@meta` stubs included): modules named
---`@std.<name>`; internal parts and the template functions' stub are
---left out. Cached as every model is.
---@param opts? {timeout?: number}
---@return table? model
---@return string? message
---@return string? code
function model.std(opts)
  local luals = require("luna.cmd.lib.luals")
  local home, err = luals.home()
  if not home then return nil, err, "E0002" end
  -- In luna's own tree, @std's sources (what is edited, no rebuild
  -- between); else the copy installed as LuaLS's library.
  local source = model.std_source()
  if source then
    return model.cached(source, {
      paths = { "?.lua" }, std_source = source, ignore = { "deps", ".*" }, timeout = opts and opts.timeout,
    }, { root = source, dirs = {}, module_name = model.std_source_name }, "std-source")
  end
  local dir = home .. "/luna/library"
  return model.cached(dir, { paths = { "?.lua" }, library = false, timeout = opts and opts.timeout }, {
    root = fs.realpath(dir) or dir,
    dirs = {},
    module_name = function(file)
      local rest = file:match("^@std/(.+)%.lua$")
      if not rest or ("/" .. rest .. "/"):find("/internal/", 1, true) or rest:match("_env$") then return nil end
      return "@std." .. rest:gsub("/", ".")
    end,
  }, "std-library")
end

---luna's own @std sources (`src/std` next to this luna, as in its
---repository), or nil for an installed luna.
---@return string?
function model.std_source()
  local dir = fs.realpath(require("luna.internal").prefix() .. "/src/std")
  if dir and fs.is_file(dir .. "/std.c") then return dir end
  return nil
end

---The names of @std's modules (`fs`, `http`), as a set, from the install's
---library or luna's sources: a directory listing, no model is built.
---@return table<string, boolean>
function model.std_modules()
  local set = {}
  local source = model.std_source()
  if source then
    for _, name in ipairs(fs.list(source) or {}) do
      if fs.is_file(source .. "/" .. name .. "/" .. name .. ".lua") then set[name] = true end
    end
    return set
  end
  local home = require("luna.cmd.lib.luals").home()
  for _, file in ipairs(home and fs.list(home .. "/luna/library/@std") or {}) do
    local name = file:match("^(.+)%.lua$")
    if name and not name:match("_env$") then set[name] = true end
  end
  return set
end

---A module's name from a file of @std's sources: `fs/fs.lua` is
---`@std.fs`, `http/server.lua` `@std.http.server`; internal parts and
---fetched dependencies are none.
---@param file string relative to src/std
---@return string?
function model.std_source_name(file)
  local first, rest = file:match("^([%w_]+)/(.+)%.lua$")
  if not first or ("/" .. rest .. "/"):find("/internal/", 1, true) or ("/" .. rest):find("/deps/", 1, true)
    or rest:match("_env$") then
    return nil
  end
  if rest == first then return "@std." .. first end
  return "@std." .. first .. "." .. rest:gsub("/", ".")
end

---Fills `m.names`: every documented name (modules, their items, types
---and their members) -> `{kind, path}`, by every way it can be written:
---a module's item by `module.item`, a type's member by `Type.member` and
---`Type:method`, @std's names also without `@` and as `std.`.
---@param m table
function model.index(m)
  local names = {}
  local function add(name, entry)
    if names[name] == nil then names[name] = entry end
  end
  local function add_std(name, entry)
    add(name, entry)
    local short = name:match("^@std%.(.+)$")
    if short then
      add("std." .. short, entry)
      add(short, entry)
    end
  end
  for _, mod in ipairs(m.modules) do
    add_std(mod.name, { kind = "module", path = mod.name })
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do add_std(item.path, { kind = item.kind, path = item.path }) end
    end
  end
  -- A re-export is a name of what it takes (`re.make2` is `util.make`).
  for _, mod in ipairs(m.modules) do
    for _, item in ipairs(mod.reexports or {}) do
      local target = names[item.reexport] or names[mod.name .. "." .. item.reexport]
      if target then add_std(item.path, target) end
    end
  end
  for _, t in ipairs(m.types) do
    -- An enum named as the field it is (`---@enum M.color` on
    -- `M.color = {…}`): the type says more.
    if names[t.name] and names[t.name].kind == "value" then names[t.name] = nil end
    add_std(t.name, { kind = "type", path = t.name })
    for _, list in ipairs({ t.fields, t.methods, t.metamethods }) do
      for _, item in ipairs(list) do
        add_std(item.path, { kind = item.kind, path = item.path })
        add_std(t.name .. "." .. tostring(item.name), { kind = item.kind, path = item.path })
      end
    end
  end
  m.names = names
end

---Resolves `name` as written in the docs of `module` (a module's name,
---or nil): first in that module (`hello` -> `greet.hello`), then as
---written. The entry `{kind, path}`, or nil.
---@param m table
---@param name string
---@param module? string
---@return table?
function model.lookup(m, name, module)
  if module then
    local entry = m.names[module .. "." .. name] or m.names[module .. ":" .. name]
    if entry then return entry end
  end
  return m.names[name] or m.names[(name:gsub(":", "."))]
end

---What `path` (an entry's, model.lookup's) names in `m`: its kind
---("module", "type", "item") and the module, type or item itself; with
---`kind` "type", a type before an item of the same path.
---@param m table
---@param path string
---@param kind? string
---@return string? kind
---@return table? thing
function model.find(m, path, kind)
  if kind == "type" then
    for _, ty in ipairs(m.types) do
      if ty.name == path then return "type", ty end
    end
  end
  for _, mod in ipairs(m.modules) do
    if mod.name == path then return "module", mod end
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do
        if item.path == path then return "item", item end
      end
    end
  end
  for _, ty in ipairs(m.types) do
    if ty.name == path then return "type", ty end
    for _, list in ipairs({ ty.fields, ty.methods, ty.metamethods }) do
      for _, item in ipairs(list) do
        if item.path == path then return "item", item end
      end
    end
  end
  return nil
end

-- The edit distance of two names (insertions, deletions, substitutions),
-- giving up past `cap`.
local function distance(a, b, cap)
  if math.abs(#a - #b) > cap then return cap + 1 end
  local previous = {}
  for j = 0, #b do previous[j] = j end
  for i = 1, #a do
    local current, best = { [0] = i }, i
    for j = 1, #b do
      local cost = a:byte(i) == b:byte(j) and 0 or 1
      current[j] = math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
      if current[j] < best then best = current[j] end
    end
    if best > cap then return cap + 1 end
    previous = current
  end
  return previous[#b]
end

---The documented name nearest to `name` in any of `models` (at most a
---third of its length away), or nil.
---@param models table[]
---@param name string
---@return string?
function model.suggest(models, name)
  local cap = math.max(1, math.floor(#name / 3))
  local best, best_d
  for _, m in ipairs(models) do
    local keys = {}
    for key in pairs(m.names) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
      local d = distance(name, key, cap)
      if d <= cap and (not best_d or d < best_d) then best, best_d = key, d end
    end
  end
  return best
end

---Resolves every link of every doc text: `links` on each module, item
---and type, `{name = path | false}` (false: it resolves to nothing).
---@param m table
function model.resolve_links(m)
  local function resolve(thing, module)
    local found = links_of(thing.doc)
    if #found == 0 then return end
    thing.links = {}
    for _, name in ipairs(found) do
      local entry = model.lookup(m, name, module)
      thing.links[name] = entry and entry.path or false
    end
  end
  for _, mod in ipairs(m.modules) do
    resolve(mod, mod.name)
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do resolve(item, mod.name) end
    end
  end
  for _, t in ipairs(m.types) do
    resolve(t, t.module)
    for _, list in ipairs({ t.fields, t.methods, t.metamethods }) do
      for _, item in ipairs(list) do resolve(item, t.name) end
    end
  end
end

return model

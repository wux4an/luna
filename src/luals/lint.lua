-- What luna's lints share (internals/specs/luna-lint.md): their names, their
-- messages in LuaLS's languages, and the questions they ask of the code
-- (is this a module of @std, is this definition @std's). Loaded inside
-- LuaLS by luna's plugin, as `luna.lint`.
local files = require("files")
local lang = require("language")
local guide = require("parser.guide")
local vm = require("vm")

local lint = {}

-- A file uri's path (LuaLS's file-uri).
local function furi_path(uri)
  -- (Windows: luna spells the drive in capitals and with `/`)
  local path = require("file-uri").decode(uri):gsub("\\", "/")
  return (path:gsub("^(%a):", function(drive) return drive:upper() .. ":" end))
end

-- (Windows: LuaLS may give the file's name with backslashes)
local here = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/[^/]*$")
local LIBRARY = here .. "/library/@std/"

-- Messages by LuaLS's language (luna asks for es-419 or pt-br, else en-us).
local MESSAGES = {
  ["missing-std-module"] = {
    ["en-us"] = "@std has no module `%s`",
    ["es-419"] = "@std no tiene el módulo `%s`",
    ["pt-br"] = "@std não tem o módulo `%s`",
  },
  ["thread-upvalue"] = {
    ["en-us"] =
    "a thread's function cannot use `%s`, a local of the code around it (require modules inside it, pass values as arguments)",
    ["es-419"] =
    "la función de un hilo no puede usar `%s`, un local del código de afuera (requiere los módulos dentro, pasa los valores como argumentos)",
    ["pt-br"] =
    "a função de uma thread não pode usar `%s`, um local do código de fora (faça require dos módulos dentro, passe os valores como argumentos)",
  },
  ["embed-unresolved"] = {
    ["en-us"] = "`luna build` embeds only literal strings: this argument is not one",
    ["es-419"] = "`luna build` solo incrusta cadenas literales: este argumento no lo es",
    ["pt-br"] = "`luna build` só embute strings literais: este argumento não é uma",
  },
  ["embed-not-local"] = {
    ["en-us"] = "`luna build` follows `%s` only on a local (or upvalue) that holds `require(\"@std.embed\")`",
    ["es-419"] = "`luna build` sigue `%s` solo sobre un local (o upvalue) que guarda `require(\"@std.embed\")`",
    ["pt-br"] = "`luna build` segue `%s` só sobre um local (ou upvalue) que guarda `require(\"@std.embed\")`",
  },
  ["format-few"] = {
    ["en-us"] = "the format has %d conversion(s) and gets %d value(s)",
    ["es-419"] = "el formato tiene %d conversión(es) y recibe %d valor(es)",
    ["pt-br"] = "o formato tem %d conversão(ões) e recebe %d valor(es)",
  },
  ["format-many"] = {
    ["en-us"] = "the format has %d conversion(s) and gets %d value(s): the extra ones are dropped",
    ["es-419"] = "el formato tiene %d conversión(es) y recibe %d valor(es): los de más se descartan",
    ["pt-br"] = "o formato tem %d conversão(ões) e recebe %d valor(es): os a mais são descartados",
  },
  ["format-bad"] = {
    ["en-us"] =
    "`%s` is not a conversion of string.format (%%c %%d %%i %%o %%u %%x %%X %%e %%E %%f %%g %%G %%q %%s %%%%)",
    ["es-419"] =
    "`%s` no es una conversión de string.format (%%c %%d %%i %%o %%u %%x %%X %%e %%E %%f %%g %%G %%q %%s %%%%)",
    ["pt-br"] =
    "`%s` não é uma conversão de string.format (%%c %%d %%i %%o %%u %%x %%X %%e %%E %%f %%g %%G %%q %%s %%%%)",
  },
  ["int64-number-compare"] = {
    ["en-us"] = "Lua 5.1 never compares an int64 with a number: `%s` raises (use x:lt(n), or int64(n))",
    ["es-419"] = "Lua 5.1 nunca compara un int64 con un número: `%s` lanza un error (usa x:lt(n), o int64(n))",
    ["pt-br"] = "Lua 5.1 nunca compara um int64 com um número: `%s` lança um erro (use x:lt(n), ou int64(n))",
  },
  ["int64-equal"] = {
    ["en-us"] = "an int64 is never equal to a number in Lua 5.1: `%s` is always %s (use x:cmp(n) == 0, or int64(n))",
    ["es-419"] = "un int64 nunca es igual a un número en Lua 5.1: `%s` siempre es %s (usa x:cmp(n) == 0, o int64(n))",
    ["pt-br"] = "um int64 nunca é igual a um número em Lua 5.1: `%s` é sempre %s (use x:cmp(n) == 0, ou int64(n))",
  },
  ["unchecked-result"] = {
    ["en-us"] = "the error of `%s` is never checked (it returns nil and a message when it fails)",
    ["es-419"] = "el error de `%s` nunca se revisa (devuelve nil y un mensaje cuando falla)",
    ["pt-br"] = "o erro de `%s` nunca é verificado (retorna nil e uma mensagem quando falha)",
  },
  ["non-literal-require"] = {
    ["en-us"] = "`luna build` cannot follow a require of a value: the module must come by a literal require",
    ["es-419"] = "`luna build` no puede seguir un require de un valor: el módulo debe venir por un require literal",
    ["pt-br"] = "`luna build` não pode seguir um require de um valor: o módulo deve vir por um require literal",
  },
  ["pcall-of-call"] = {
    ["en-us"] =
    "`%s` calls the function before pcall runs: its error is not caught (pass the function and its arguments)",
    ["es-419"] =
    "`%s` llama a la función antes de que pcall corra: su error no se atrapa (pasa la función y sus argumentos)",
    ["pt-br"] = "`%s` chama a função antes de o pcall rodar: seu erro não é capturado (passe a função e seus argumentos)",
  },
  ["self-assignment"] = {
    ["en-us"] = "`%s` is assigned to itself",
    ["es-419"] = "`%s` se asigna a sí mismo",
    ["pt-br"] = "`%s` é atribuído a si mesmo",
  },
  ["std-alias"] = {
    ["en-us"] = "`%s` is an alias: write `require(\"@std.%s\")`",
    ["es-419"] = "`%s` es un alias: escribe `require(\"@std.%s\")`",
    ["pt-br"] = "`%s` é um alias: escreva `require(\"@std.%s\")`",
  },
  ["redundant-nil"] = {
    ["en-us"] = "a local starts as nil without `= nil`",
    ["es-419"] = "un local empieza en nil sin `= nil`",
    ["pt-br"] = "um local começa em nil sem `= nil`",
  },
  ["flippable-negation"] = {
    ["en-us"] = "`%s` reads better as `%s`",
    ["es-419"] = "`%s` se lee mejor como `%s`",
    ["pt-br"] = "`%s` fica mais legível como `%s`",
  },
  ["bool-comparison"] = {
    ["en-us"] = "comparing a boolean with `%s`: write `%s`",
    ["es-419"] = "comparar un booleano con `%s`: escribe `%s`",
    ["pt-br"] = "comparar um booleano com `%s`: escreva `%s`",
  },
  ["concat-in-loop"] = {
    ["en-us"] = "`%s` grows a string in a loop (each step copies it): collect the parts in a table and table.concat them",
    ["es-419"] =
    "`%s` hace crecer una cadena en un bucle (cada paso la copia): junta las partes en una tabla y usa table.concat",
    ["pt-br"] =
    "`%s` faz crescer uma string em um laço (cada passo a copia): junte as partes numa tabela e use table.concat",
  },
  ["missing-doc"] = {
    ["en-us"] = "`%s` is public and has no docs",
    ["es-419"] = "`%s` es público y no tiene documentación",
    ["pt-br"] = "`%s` é público e não tem documentação",
  },
  ["missing-param-type"] = {
    ["en-us"] = "parameter `%s` of `%s` has no ---@param type",
    ["es-419"] = "el parámetro `%s` de `%s` no tiene tipo ---@param",
    ["pt-br"] = "o parâmetro `%s` de `%s` não tem tipo ---@param",
  },
  ["missing-return-doc"] = {
    ["en-us"] = "`%s` returns values and has no ---@return",
    ["es-419"] = "`%s` devuelve valores y no tiene ---@return",
    ["pt-br"] = "`%s` retorna valores e não tem ---@return",
  },
  ["bare-url"] = {
    ["en-us"] = "a bare URL is no link: write `<%s>`",
    ["es-419"] = "una URL suelta no es un enlace: escribe `<%s>`",
    ["pt-br"] = "uma URL solta não é um link: escreva `<%s>`",
  },
  ["unknown-doc-section"] = {
    ["en-us"] = "`# %s` is not a section of an item's docs (Examples, Errors, Raises, Notes)",
    ["es-419"] = "`# %s` no es una sección de la documentación de un elemento (Examples, Errors, Raises, Notes)",
    ["pt-br"] = "`# %s` não é uma seção da documentação de um item (Examples, Errors, Raises, Notes)",
  },
  ["missing-example"] = {
    ["en-us"] = "`%s` is public and its docs have no example",
    ["es-419"] = "`%s` es público y su documentación no tiene ejemplo",
    ["pt-br"] = "`%s` é público e sua documentação não tem exemplo",
  },
  ["table-insert-append"] = {
    ["en-us"] = "`%s` appends through a call: `%s` does it without one",
    ["es-419"] = "`%s` agrega mediante una llamada: `%s` lo hace sin ella",
    ["pt-br"] = "`%s` acrescenta por meio de uma chamada: `%s` faz isso sem ela",
  },
}

---Whether a file is none of @std's docs, as luna doc reads them: an
---internal part, a third-party file under `deps/`, a template's stub
---(`*_env.lua`). The doc lints say nothing of it.
---@param state table
---@return boolean
function lint.undocumented(state)
  local path = state.uri and furi_path(state.uri) or ""
  for _, dir in ipairs({ package.loaded["luna.std_source"] or false, LIBRARY }) do
    if dir then
      local prefix = dir:gsub("/*$", "/")
      local rest = "/" .. path:sub(#prefix + 1)
      if path:sub(1, #prefix) == prefix
        and (rest:find("/internal/", 1, true) or rest:find("/deps/", 1, true) or rest:match("_env%.lua$")) then
        return true
      end
    end
  end
  return false
end

---The docs of a definition: its whole comment block. LuaLS binds the
---annotations of one block to different nodes: `---@see`, `---@deprecated`,
---`---@version`, `---@source` and `---@type` to the statement (`m.f = …`,
---`function m.f`), `---@param`, `---@return` and the rest to its function, and
---the prose to whichever comes first: a node's `bindDocs` alone loses the
---rest of the block. Every doc knows its block (`bindGroup`): the docs of
---the blocks `nodes` have docs of, in order (luna doc reads the whole
---`---` block, `luna.cmd.doc.comments`).
---@param ... table? the nodes the block can be bound to
---@return table[]
function lint.bound_docs(...)
  local out, seen = {}, {}
  local function add(doc)
    if not seen[doc] then
      seen[doc] = true
      out[#out + 1] = doc
    end
  end
  for i = 1, select("#", ...) do
    local node = select(i, ...)
    for _, doc in ipairs(node and node.bindDocs or {}) do
      -- (A doc without a group, as LuaLS's own virtual ones, stands alone.)
      for _, member in ipairs(doc.bindGroup or { doc }) do add(member) end
    end
  end
  table.sort(out, function(a, b) return a.start < b.start end)
  return out
end

---The items a file exports (luna doc's public items): the fields of the
---local table its main chunk returns (`function M.f`, `function M:f`,
---`M.x = v`), each `{source, name, key, value, docs, func}`, private ones
---(`_name`, `---@private`, `---@package`) left out. `key` is the node
---of the name, `docs` the comment's nodes.
---@param state table
---@return table[]
function lint.exports(state)
  local returned, out, tables = {}, {}, {}
  if lint.undocumented(state) then return out end
  -- What the main chunk returns: a local (also through setmetatable(M,
  -- ...)), or a table literal; a local's own table literal is exported too.
  for _, ret in ipairs(state.ast.returns or {}) do
    for _, value in ipairs(ret) do
      if value.type == "call" and value.node and value.node[1] == "setmetatable" and value.args then
        value = value.args[1]
      end
      if value and value.type == "getlocal" and value.node then
        returned[value.node] = true
        local init = value.node.value
        if init and init.type == "table" then tables[#tables + 1] = { node = init, owner = value.node[1] } end
      elseif value and value.type == "table" then
        tables[#tables + 1] = { node = value, owner = "M" }
      end
    end
  end
  local private = { ["doc.private"] = true, ["doc.package"] = true, ["doc.protected"] = true }
  -- Metamethods a user relies on are public (luna.cmd.doc.model's
  -- USED_METAMETHODS, the same list); other `_names` are private.
  local used = {}
  for n in ("__eq __lt __le __tostring __call __len __concat __unm __add __sub __mul __div __mod __pow __idiv __band __bor __bxor __shl __shr __bnot __pairs"):gmatch("%S+") do used[n] = true end
  local function is_private(name, docs)
    if type(name) ~= "string" or (name:sub(1, 1) == "_" and not used[name]) then return true end
    for _, doc in ipairs(docs) do
      if private[doc.type] then return true end
    end
    return false
  end
  for _, t in ipairs(tables) do
    for _, field in ipairs(t.node) do
      local name = field.type == "tablefield" and field.field and field.field[1]
      local docs = lint.bound_docs(field, field.value)
      if name and not is_private(name, docs) then
        local value = field.value
        out[#out + 1] = {
          source = field,
          name = t.owner .. "." .. name,
          key = field.field,
          value = value,
          docs = docs,
          func = value and value.type == "function" and value or nil,
        }
      end
    end
  end
  for _, kind in ipairs({ "setfield", "setmethod" }) do
    guide.eachSourceType(state.ast, kind, function(source)
      local node = source.node
      if not (node and node.type == "getlocal" and returned[node.node]) then return end
      if guide.getParentFunction(source) ~= state.ast then return end
      local name = guide.getKeyName(source)
      local docs = lint.bound_docs(source, source.value)
      if is_private(name, docs) then return end
      local value = source.value
      out[#out + 1] = {
        source = source,
        name = node[1] .. (kind == "setmethod" and ":" or ".") .. name,
        key = source.field or source.method or source,
        value = value,
        docs = docs,
        func = value and value.type == "function" and value or nil,
      }
    end)
  end
  return out
end

---The prose lines of an item's comment (its `---` lines that are no
---annotation), each `{text, start}`: `start` is the text's position.
---@param docs table[]
---@return {text: string, start: integer}[]
function lint.doc_lines(docs)
  local out = {}
  for _, doc in ipairs(docs) do
    -- Docs are `---` lines (as luna doc reads them): a `--` comment at
    -- the end of a line is no doc.
    local text = doc.type == "doc.comment" and doc.comment and doc.comment.type == "comment.short"
      and doc.comment.text or ""
    if text:sub(1, 1) == "-" then
      -- `--- x`: the comment's text is `- x`; its position is after `--`.
      local skip = #(text:match("^%-? ?") or "")
      out[#out + 1] = { text = text:sub(skip + 1), start = doc.comment.start + 2 + skip }
    end
  end
  return out
end

---Whether the `---` block right above `node`'s line has a line of prose,
---as luna doc reads it: LuaLS gives the prose above a `---@class` to the
---class, not to the table under it.
---@param uri string
---@param node table
---@return boolean
function lint.prose_above(uri, node)
  local text = files.getText(uri)
  if not text then return false end
  local lines = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  local row = guide.rowColOf(node.start)
  for i = row, 1, -1 do
    local rest = lines[i]:match("^%s*%-%-%-(.*)$")
    if not rest then return false end
    if rest:match("%S") and not rest:match("^%s*@") and not rest:match("^%s*|") then return true end
  end
  return false
end

---Whether an item's comment has an example: a ```lua block or an
---`@example` (luna's tag).
---@param uri string
---@param docs table[]
---@return boolean
function lint.has_example(uri, docs)
  for _, doc in ipairs(docs) do
    local text = lint.text(uri, doc)
    if text:find("```lua", 1, true) or text:find("@example", 1, true) then return true end
  end
  return false
end

---Where to write annotations for a function's statement: the 0-based
---line it starts on, that line's text (what a fix checks is still
---there) and its indentation.
---@param uri string
---@param export table
---@return integer line
---@return string text
---@return string indent
function lint.annotation_place(uri, export)
  local state = files.getState(uri)
  local text = files.getText(uri)
  local start = export.source.start
  if export.func and export.func.start < start then start = export.func.start end
  local row = guide.rowColOf(start)
  local offset = guide.positionToOffset(state, guide.positionOf(row, 0))
  local line = text:match("^[^\n]*", offset + 1) or ""
  return row, line, line:match("^%s*")
end

---The type LuaLS infers for a node, as it shows it; nil when it cannot
---tell (`unknown`, `any`).
---@param uri string
---@param node table
---@return string?
function lint.inferred(uri, node)
  local vm = require("vm")
  local view = vm.getInfer(node):view(uri)
  if not view or view == "" or view == "unknown" or view == "any" or view:find("unknown", 1, true) then
    return nil
  end
  return view
end

---A message in LuaLS's language, formatted with `...`.
---@param key string
---@return string
function lint.message(key, ...)
  local texts = MESSAGES[key]
  return (texts[lang.id] or texts["en-us"]):format(...)
end

---The text of a node in its file.
---@param uri string
---@param node table
---@return string
function lint.text(uri, node)
  local state = files.getState(uri)
  local text = files.getText(uri)
  if not state or not text then return "" end
  return text:sub(guide.positionToOffset(state, node.start) + 1, guide.positionToOffset(state, node.finish))
end

---The text of the file after `node`, up to the end of its line.
---@param uri string
---@param node table
---@return string
function lint.rest_of_line(uri, node)
  local state = files.getState(uri)
  local text = files.getText(uri)
  if not state or not text then return "" end
  return text:match("^[^\n]*", guide.positionToOffset(state, node.finish) + 1) or ""
end

-- luna's own src/std when that is what is checked (the plugin's
-- --std-source), else false: modules are then the library's.
local function source()
  return package.loaded["luna.std_source"] or false
end

---Whether @std has a module named `name` (`fs`, `http.server`): a file of
---the library next to this plugin (or of luna's src/std).
---@param name string
---@return boolean
function lint.std_exists(name)
  if not name:match("^[%w_]+$") and not name:match("^[%w_]+%.[%w_.]*[%w_]$") then return false end
  local file
  if source() then
    local first, rest = name:match("^([%w_]+)%.?(.*)$")
    file = source() .. "/" .. first .. "/" .. (rest == "" and first or rest:gsub("%.", "/")) .. ".lua"
  else
    file = LIBRARY .. name:gsub("%.", "/") .. ".lua"
  end
  local handle = io.open(file, "rb")
  if handle then
    handle:close()
    return true
  end
  return false
end

---The @std file (`fs.lua`, `async.lua`, `http/server.lua`) that defines
---what `node` is, from its definitions; nil when none is @std's.
---@param node table
---@return string?
function lint.std_file(node)
  for _, def in ipairs(vm.getDefs(node)) do
    local uri = (guide.getUri(def) or ""):gsub("%%40", "@")
    local file = uri:match("/library/@std/(.+)$")
    if not file and source() then
      -- src/std/<m>/<m>.lua is the library's <m>.lua.
      file = furi_path(uri):match("^" .. source():gsub("%p", "%%%0") .. "/(.+)$")
      local module = file and file:match("^([%w_]+)/([%w_]+)%.lua$")
      if module and file == module .. "/" .. module .. ".lua" then file = module .. ".lua" end
    end
    if file then return file end
  end
  return nil
end

---The arguments of a call without a method call's `self`.
---@param call table
---@return table[]
function lint.args(call)
  local args = {}
  for i, arg in ipairs(call.args or {}) do
    if not (i == 1 and arg.type == "self") then args[#args + 1] = arg end
  end
  return args
end

-- string.format's calls (format-arguments, format-extra-arguments).
local CONVERSIONS = "cdiouxXeEfgGqs"

---The number of values a literal format takes, or nil and the conversion
---Lua 5.1 does not have.
function lint.format_conversions(format)
  local count, i = 0, 1
  while true do
    local at = format:find("%", i, true)
    if not at then return count end
    if format:sub(at + 1, at + 1) == "%" then
      i = at + 2
    else
      local spec, conv = format:match("^(%%[-+ #0]*%d*%.?%d*)(.?)", at)
      if conv == "" or not CONVERSIONS:find(conv, 1, true) then return nil, spec .. conv end
      count = count + 1
      i = at + #spec + 1
    end
  end
end

---The literal format (its node) and the values of a `string.format` or
---`("..."):format` call, or nil.
function lint.format_call(call)
  local node = call.node
  if not node then return nil end
  if node.type == "getmethod" and guide.getKeyName(node) == "format" then
    local receiver = node.node
    if receiver and receiver.type == "paren" then receiver = receiver.exp end
    if receiver and receiver.type == "string" then return receiver, lint.args(call) end
  elseif node.type == "getfield" and guide.getKeyName(node) == "format" and node.node
    and node.node.type == "getglobal" and node.node[1] == "string" then
    local args = lint.args(call)
    if args[1] and args[1].type == "string" then
      return args[1], { select(2, table.unpack(args)) }
    end
  end
  return nil
end

return lint

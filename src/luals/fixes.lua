-- What luna corrects in LuaLS's behaviour, from inside it (internals/specs/luals.md, decision 18): luna never edits
-- LuaLS's files, so its plugin applies these to the modules LuaLS has loaded. Each is applied once per process and
-- only to a module LuaLS loaded itself (the language server and `--check` both load the diagnostics provider before
-- any plugin): nothing is loaded here that LuaLS would not have.
local fixes = {}

-- A traceback for an error that is raised again (LuaLS logs what reaches its own handler).
local function traceback(err) return debug.traceback(tostring(err), 2) end

-- A change that is never diagnosed (LuaLS 3.19.2, provider/diagnostic.lua). A change of a document starts a
-- diagnosis of it, a coroutine with the id `diag:<uri>`, and a newer change closes that id before it starts its own.
-- But `clear`, which a diagnosis calls to publish an empty list, closes `diag:<uri>` too: from inside a diagnosis it
-- takes the id away from the running diagnosis, which then can no longer be cancelled and goes on with its checks on
-- the newer text; when it ends with nothing to say, its own `clear` closes the newer change's diagnosis while that one
-- still waits to start, and the newer text is never diagnosed. A diagnosis without the id (of a document being opened,
-- of the workspace, an editor's pull) is never cancelled at all, and its last `clear` erases what the newer change
-- published.
--
-- Here a diagnosis holds `diag:<uri>` while it runs, so any newer change cancels it, and its `clear` closes only the
-- diagnoses that were waiting before it started (as LuaLS does: they are of older text), never one that came after.
function fixes.stale_diagnosis()
  local diagnostic, await = package.loaded["provider.diagnostic"], package.loaded["await"]
  if type(diagnostic) ~= "table" or type(await) ~= "table" or type(await.idMap) ~= "table"
    or type(diagnostic.doDiagnostic) ~= "function" or type(diagnostic.clear) ~= "function" then
    return false
  end
  if diagnostic.luna_stale_diagnosis then return true end
  diagnostic.luna_stale_diagnosis = true
  local diagnose, clear = diagnostic.doDiagnostic, diagnostic.clear
  local weak = { __mode = "k" }
  -- The running diagnoses: coroutine -> {uri, older = the diagnoses of that uri waiting when it started}.
  local running = setmetatable({}, weak)

  diagnostic.doDiagnostic = function(uri, ...)
    local co, main = coroutine.running()
    if main or type(uri) ~= "string" then return diagnose(uri, ...) end
    local id = "diag:" .. uri
    local older = setmetatable({}, weak)
    for other in pairs(await.idMap[id] or {}) do
      if other ~= co then older[other] = true end
    end
    local held = await.idMap[id] ~= nil and await.idMap[id][co] ~= nil
    if not held then await.setID(id) end
    local outer = running[co]
    running[co] = { uri = uri, older = older }
    local results = table.pack(xpcall(diagnose, traceback, uri, ...))
    running[co] = outer
    if not held and await.idMap[id] then await.idMap[id][co] = nil end
    if not results[1] then error(results[2], 0) end
    return table.unpack(results, 2, results.n)
  end

  diagnostic.clear = function(uri, ...)
    local state = running[coroutine.running()]
    if not state or state.uri ~= uri then return clear(uri, ...) end
    -- (what `clear` may close: the older diagnoses; the running one and the newer ones are out of its reach)
    local id = "diag:" .. uri
    local closable, kept
    for co, value in pairs(await.idMap[id] or {}) do
      if state.older[co] then
        closable = closable or setmetatable({}, weak)
        closable[co] = value
      else
        kept = kept or setmetatable({}, weak)
        kept[co] = value
      end
    end
    await.idMap[id] = closable
    local results = table.pack(xpcall(clear, traceback, uri, ...))
    await.idMap[id] = kept
    if not results[1] then error(results[2], 0) end
    return table.unpack(results, 2, results.n)
  end
  return true
end

-- Applies every fix; one that finds nothing to fix (another LuaLS) says so in LuaLS's log.
function fixes.apply()
  for _, name in ipairs({ "stale_diagnosis" }) do
    local ok, applied = pcall(fixes[name])
    ---@diagnostic disable-next-line: undefined-global
    local logger = log
    if not ok or not applied then
      if logger then logger.warn("luna: fix " .. name .. " not applied: " .. tostring(applied)) end
    elseif logger then
      logger.info("luna: fix " .. name .. " applied")
    end
  end
end

return fixes

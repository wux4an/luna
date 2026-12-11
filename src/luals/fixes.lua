-- What luna corrects in LuaLS's behaviour, from inside it (internals/specs/luals.md, decision 18): luna never edits
-- LuaLS's files, so its plugin applies these to the modules LuaLS has loaded. Each is applied once per process and
-- only to a module LuaLS loaded itself (the language server and `--check` both load the diagnostics provider before
-- any plugin): nothing is loaded here that LuaLS would not have.
local fixes = {}

-- A change that is never diagnosed (LuaLS 3.19.2, provider/diagnostic.lua). A change of a document starts a
-- diagnosis of it, a coroutine that waits 0.1 s with the id `diag:<uri>`, and a newer change closes that id before it
-- starts its own. But `clear`, which a diagnosis calls to publish an empty list, closes `diag:<uri>` too: from inside
-- a diagnosis it takes the id away from the running diagnosis, which then can no longer be cancelled and goes on with
-- its checks on the newer text; when it ends with nothing to say, its own `clear` closes the newer change's diagnosis
-- while that one still waits, and the newer text is never diagnosed.
--
-- Here the `clear` a diagnosis calls closes only what LuaLS meant it to: the diagnoses of that document that were
-- already waiting when it started (their text is not newer than its own). The running diagnosis keeps its id, so the
-- next change cancels it, and a diagnosis that started waiting later is never closed by an older one. `clear` outside a
-- diagnosis is LuaLS's own.
function fixes.stale_diagnosis()
  local diagnostic, await = package.loaded["provider.diagnostic"], package.loaded["await"]
  if type(diagnostic) ~= "table" or type(await) ~= "table" or type(await.idMap) ~= "table"
    or type(diagnostic.doDiagnostic) ~= "function" or type(diagnostic.clear) ~= "function" then
    return false, "LuaLS's diagnostics provider is not the one this fix knows"
  end
  if diagnostic.luna_stale_diagnosis then return true, "already" end
  diagnostic.luna_stale_diagnosis = true
  local diagnose, clear = diagnostic.doDiagnostic, diagnostic.clear
  local weak = { __mode = "k" }
  -- The running diagnoses: coroutine -> {uri, waiting = the diagnoses of that uri waiting when it started}.
  local running = setmetatable({}, weak)

  diagnostic.doDiagnostic = function(uri, ...)
    local co, main = coroutine.running()
    if main or type(uri) ~= "string" then return diagnose(uri, ...) end
    local waiting = setmetatable({}, weak)
    for other in pairs(await.idMap["diag:" .. uri] or {}) do
      if other ~= co and not running[other] then waiting[other] = true end
    end
    local outer = running[co]
    running[co] = { uri = uri, waiting = waiting }
    -- (an error goes to LuaLS's own handler as it was raised, and the mark stays: a refresh's coroutine is then
    -- ending, and a workspace diagnosis's goes on to its next file, whose call marks it again, and calls `clear`
    -- only from here)
    diagnose(uri, ...)
    running[co] = outer
  end

  diagnostic.clear = function(uri, ...)
    local state = running[coroutine.running()]
    if not state or state.uri ~= uri then return clear(uri, ...) end
    -- What `clear` may close: the diagnoses that were waiting when this one started and still wait. The running one and
    -- the newer ones are out of its reach while it runs.
    local id = "diag:" .. uri
    local closable, kept
    for co, value in pairs(await.idMap[id] or {}) do
      if state.waiting[co] and not running[co] then
        closable = closable or setmetatable({}, weak)
        closable[co] = value
      else
        kept = kept or setmetatable({}, weak)
        kept[co] = value
      end
    end
    await.idMap[id] = closable
    local ok, err = pcall(clear, uri, ...)
    -- (back with whatever registered meanwhile)
    local now = await.idMap[id]
    if now and kept then
      for co, value in pairs(kept) do now[co] = value end
    elseif kept then
      await.idMap[id] = kept
    end
    if not ok then error(err, 0) end
  end
  return true
end

-- Applies every fix and says in LuaLS's log, once per process (the plugin is loaded once per workspace scope), what it
-- did or why a fix was not applied.
function fixes.apply()
  ---@diagnostic disable-next-line: undefined-global
  local logger = log
  local said = package.loaded["luna.fixes.said"] or {}
  package.loaded["luna.fixes.said"] = said
  for _, name in ipairs({ "stale_diagnosis" }) do
    local ok, applied, why = pcall(fixes[name])
    if logger and not said[name] then
      said[name] = true
      if ok and applied then
        logger.info("luna: fix " .. name .. " applied")
      else
        logger.warn("luna: fix " .. name .. " not applied: " .. tostring(ok and why or applied))
      end
    end
  end
end

return fixes

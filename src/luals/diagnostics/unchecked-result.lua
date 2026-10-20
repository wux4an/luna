-- L2050 unchecked-result: a call of an @std function that returns
-- `nil, message, code` on failure (docs/specs/std-conventions.md), as a
-- statement: the failure goes unnoticed.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")
local vm = require("vm")

local ERROR_NAMES = {err = true, message = true, msg = true}

-- Whether a definition's annotations say its second return is the error.
local function returns_error(def)
    local func = def.type == "function" and def or def.value
    if not func or func.type ~= "function" or not func.bindDocs then return false end
    for _, doc in ipairs(func.bindDocs) do
        if doc.type == "doc.return" then
            for _, rtn in ipairs(doc.returns) do
                if rtn.returnIndex == 2 and rtn.name and ERROR_NAMES[rtn.name[1]] then return true end
            end
        end
    end
    return false
end

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        if not guide.isBlockType(call.parent) or call.parent.filter == call then return end
        if not lint.std_file(call.node) then return end
        for _, def in ipairs(vm.getDefs(call.node)) do
            if returns_error(def) then
                callback({start = call.start, finish = call.finish,
                    message = lint.message("unchecked-result", lint.text(uri, call.node))})
                return
            end
        end
    end)
end

-- @std.sql's pool (docs/specs/std-sql.md, "Transactions and the pool"):
-- the writer's turn of a database with one writer, shared by every
-- `db` of one file in a Lua state, reentrant for the task that holds it,
-- waited for through @std.async when the program loaded it; and the
-- reading connections. Internal.

local M = {}

-- Who runs: the main thread is one owner (also once @std.async is loaded
-- in the middle of a transaction); a task is @std.async's task (the same
-- object through pcall's worker coroutines).
local MAIN = {}
function M.current()
    if coroutine.running() == nil then return MAIN end
    local async = package.loaded["@std.async"]
    if async then
        local task = async._current()
        if task ~= async._main() then return task end
        return MAIN
    end
    return MAIN
end

-- Turns by key (a file's absolute path); weak values: a turn lives while
-- a database refers to it.
local turns = setmetatable({}, {__mode = "v"})

---The turn of `key` (a new one for a memory database: nil key).
function M.turn(key)
    if key == nil then return {depth = 0} end
    local t = turns[key]
    if not t then
        t = {depth = 0}
        turns[key] = t
    end
    return t
end

---Takes the turn for the running task (again, if it holds it) to write
---through `conn`: holding it through another connection of the same file
---raises (that write would wait for the task's own lock).
function M.acquire(turn, conn)
    local cur = M.current()
    if turn.owner == cur then
        if conn and turn.conn and turn.conn ~= conn then
            error("sql: this task holds the writer's turn of this file through another database "
                  .. "(open the file once, or write through tx)", 3)
        end
        turn.depth = turn.depth + 1
        return
    end
    local async = package.loaded["@std.async"]
    if async then
        -- a holder that took the turn before @std.async was loaded holds no
        -- mutex: wait for it by polling
        while turn.owner ~= nil and not turn.locked do async.sleep(0.005) end
        turn.mutex = turn.mutex or async.mutex()
        turn.mutex:lock()
        turn.locked = true
    elseif turn.owner ~= nil then
        error("sql: the writer's turn is held by a coroutine that waits (load @std.async to wait for it)", 3)
    end
    turn.owner, turn.depth, turn.conn = cur, 1, conn
end

---Gives the turn back (the last of the holder's nested takes).
function M.release(turn)
    turn.depth = turn.depth - 1
    if turn.depth > 0 then return end
    turn.owner, turn.conn = nil, nil
    if turn.locked then
        turn.locked = false
        turn.mutex:unlock()
    end
end

---Runs `fn()` holding the turn, released whatever happens: fn's results,
---or its error raised again.
---@return any ...
function M.with_turn(turn, fn, conn)
    M.acquire(turn, conn)
    local results = {pcall(fn)}
    M.release(turn)
    if not results[1] then error(results[2], 0) end
    return unpack(results, 2, table.maxn(results))
end

return M

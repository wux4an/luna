-- How `luna run` prints a program's error (docs/specs/luna-lint.md): the
-- runtime hands it the message with its traceback in a Lua state of its
-- own (src/cmd/run/run.c); it prints the error with its code, the source
-- line and the traceback. Returns false to let the runtime print the plain
-- message (an error luna has no code for).
local classify = require("luna.cmd.diagnostics.classify")
local render = require("luna.cmd.diagnostics.render")

return function(_, message, while_loading, root)
    local info = classify.error(message, while_loading)
    if not info then return false end
    -- Chunknames are relative to the program's root (luna.root): the
    -- source is read there, and shown by its chunkname, so the error reads
    -- the same from any directory.
    local path = info.file
    if path and root and path:sub(1, 1) ~= "/" then path = root .. "/" .. path end
    -- The span: what the message names ("near '*'", "field 'raed'"), when
    -- the line has it once; else the whole line.
    local column, end_column
    local name = info.text:match("near '(.-)'") or info.text:match("'([^']+)' %(a %a+ value%)")
    local source = path and info.line and require("@std.fs").read(path)
    if name and name ~= "" and source then
        local n, line = 0, nil
        for text in (source .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            if n == info.line then line = text break end
        end
        local at = line and line:find(name, 1, true)
        if at and not line:find(name, at + 1, true) then column, end_column = at, at + #name - 1 end
    end
    local depth = 0
    local ok, tty = pcall(require, "@std.tty")
    if ok then depth = tty.colors(io.stderr) end
    io.stderr:write(render.pretty({
        level = "error", code = info.code, message = info.text, file = path, line = info.line,
        column = column, end_column = end_column,
        notes = {("`luna --explain %s`"):format(info.code)},
    }, {display = info.file, depth = depth}))
    if info.traceback then io.stderr:write("stack traceback:\n", info.traceback, "\n") end
    io.stderr:flush()
    return true
end

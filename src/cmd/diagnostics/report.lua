-- How `luna run` prints a program's error (docs/specs/luna-lint.md): the
-- runtime hands it the message with its traceback in a Lua state of its
-- own (src/cmd/run/run.c); it prints the error with its code, the source
-- line and the traceback. Returns false to let the runtime print the plain
-- message (an error luna has no code for).
local classify = require("luna.cmd.diagnostics.classify")
local render = require("luna.cmd.diagnostics.render")

return function(_, message, while_loading, root, lint)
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
        if at and line and not line:find(name, at + 1, true) then column, end_column = at, at + #name - 1 end
    end
    local depth = 0
    local ok, tty = pcall(require, "@std.tty")
    if ok then depth = tty.colors(io.stderr) end
    local item = {
        level = "error", code = info.code, message = info.text, file = path, line = info.line,
        column = column, end_column = end_column,
        notes = {("`luna --explain %s`"):format(info.code)},
    }
    -- The layout must never cost the code: a failure there prints it plain.
    local drawn, text = pcall(render.pretty, item, {display = info.file, depth = depth})
    io.stderr:write(drawn and text or ("error[%s]: %s\n  --> %s:%s\n"):format(info.code, info.text,
        tostring(info.file), tostring(info.line)))
    io.stderr:flush()
    -- The error is out; now what the linter finds on that line (seconds
    -- the first time, then cached), unless it is off.
    if path and info.line and require("@std.fs").is_file(path) then
        local middleware = require("luna.cmd.lint.middleware")
        local project = middleware.project(root)
        if lint ~= false and middleware.enabled(project) then
            local helps = middleware.explain(path, info.line, project)
            if #helps > 0 then io.stderr:write(render.help(item, helps, {depth = depth})) end
        end
    end
    if info.traceback then io.stderr:write("stack traceback:\n", info.traceback, "\n") end
    io.stderr:flush()
    return true
end

-- What luna's commands print about themselves: a user error with the
-- command's name in the error style of @std.cli's theme (red on a
-- terminal), exit code 1. An unexpected error (a bug) is raised instead,
-- with its traceback.
local color = require("@std.color")
local tty = require("@std.tty")

local ui = {}

local ERROR = color.style({fg = "red", bold = true})

-- "luna <command>: <message>" on stderr, then exit 1.
function ui.fail(command, message)
    io.stderr:write(ERROR:render("luna " .. command .. ":", tty.colors(io.stderr)), " ", message, "\n")
    os.exit(1)
end

return ui

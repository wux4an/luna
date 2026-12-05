-- `luna -e <code> [args]` and `luna - [args]` (internals/specs/luna-repl.md): code without a file. main.c
-- runs them on its fast path, like `luna run <file>`; this is the rest: the errors (no code, a terminal as
-- standard input) and the projects whose dependencies the command line has to fetch first.
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local native = require("luna.cmd.native")

local inline = {}

---Runs `luna -e` or `luna -`. `argv` is the command line after `luna`: the flag, then (for `-e`) the code,
---then the program's arguments. Returns the exit status.
---@param argv string[]
---@return integer status
function inline.run(argv)
  local flag = argv[1]
  local code, args, chunkname
  if flag == "-e" then
    if argv[2] == nil then
      ui.fail("-e", t("-e needs the code to run: luna -e 'print(1 + 1)'"), "E1301")
    end
    code, chunkname = argv[2], "=(command line)"
    args = { unpack(argv, 3) }
  else
    if require("@std.tty").is_terminal(io.stdin) then
      ui.fail("-",
        t("- reads a program from standard input, and it is a terminal: pipe a program into it, or run luna repl"),
        "E1302")
    end
    local text, message = require("@std.fs").stdin:read_all()
    if not text then ui.fail("-", tostring(message), "E0001") end
    code, chunkname = text, "=stdin"
    args = { unpack(argv, 2) }
  end
  -- Locked dependencies: .luna/deps/ made to match Luna.lock before the program looks for a module, as
  -- `luna run` does.
  local root = config.find(".")
  if root then
    local ok, err, err_code = require("luna.cmd.deps.project").ensure(root, { offline = false })
    if not ok then ui.fail(flag, err, err_code) end
  end
  local program = { flag }
  for _, value in ipairs(args) do program[#program + 1] = value end
  return native.run_inline(program, code, chunkname, flag == "-")
end

return inline

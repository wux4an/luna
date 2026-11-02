-- Writes internals/errors.md (every code of luna's registry): run it with
-- `luna run scripts/errors_md.lua > internals/errors.md`.
io.write(require("luna.cmd.diagnostics.index")())

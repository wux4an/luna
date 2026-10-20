-- Writes docs/errors.md (every code of luna's registry): run it with
-- `luna run scripts/errors_md.lua > docs/errors.md`.
io.write(require("luna.cmd.diagnostics.index")())

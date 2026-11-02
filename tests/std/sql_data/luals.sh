#!/bin/sh
# @std.sql's row types under lua-language-server (internals/specs/std-sql.md,
# "Row types"): by hand, LuaLS being a host tool. row_types.lua's lines
# marked `expect: <code>` must get that diagnostic, and no other line any.
set -eu
root=$(cd "$(dirname "$0")/../../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# @std as LuaLS resolves a require: "@std.sql.internal.x" -> @std/sql/internal/x.lua
mkdir -p "$work/lib/@std" "$work/ws"
for dir in "$root"/src/std/*/; do
    name=$(basename "$dir")
    [ -f "$dir$name.lua" ] && ln -s "$dir$name.lua" "$work/lib/@std/$name.lua"
    ln -s "$dir" "$work/lib/@std/$name"
done
cp "$root/tests/std/sql_data/row_types.lua" "$work/ws/main.lua"
cat > "$work/ws/.luarc.json" <<JSON
{"runtime.version": "Lua 5.1", "runtime.path": ["?.lua"], "workspace.library": ["$work/lib"],
 "diagnostics.disable": ["unused-local"]}
JSON
lua-language-server --check "$work/ws" --checklevel=Information --check_out_path="$work/out.json" >/dev/null 2>&1 || true
[ -f "$work/out.json" ] || echo '{}' > "$work/out.json"
"$root/luna" run "$root/tests/std/sql_data/luals_check.lua" "$work/out.json" "$work/ws/main.lua"

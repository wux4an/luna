-- luna fmt's driver (docs/specs/luna-fmt.md): one LuaLS formats every file
-- with luna's script (src/luals/format.lua), and each result is checked
-- here before anyone writes it: a file that compiled must still compile.
local fs = require("@std.fs")
local internal = require("luna.internal")
local luals = require("luna.cmd.lib.luals")
local t = require("luna.cmd.lib.i18n")

local format = {}

---Formats `files` (paths) with `options` (luna.cmd.fmt.style's, for the
---formatter): for each file, by path, `{status, text}` where status is
---"ok" (text: the formatted text), "unchanged", "parse" (it does not
---parse), "unstable" (no fixed point) or "broken" (the result would not
---compile though the file does). nil and a message when LuaLS cannot run.
---@param files string[]
---@param options table<string, string>
---@return table<string, {status: string, text?: string}>? results
---@return string? message
function format.files(files, options)
    local results = {}
    if #files == 0 then return results end
    local home, err = luals.home()
    if not home then return nil, err end
    local dir, dir_err = fs.temp_dir()
    if not dir then return nil, dir_err end
    local lines, names = {}, {}
    for key, value in pairs(options) do lines[#lines + 1] = key .. "=" .. value end
    table.sort(lines)
    lines[#lines + 1] = ""
    for i, file in ipairs(files) do
        names[file] = dir .. "/" .. i .. ".lua"
        lines[#lines + 1] = file .. "\t" .. names[file]
    end
    local request = dir .. "/request"
    local written, write_err = fs.write(request, table.concat(lines, "\n") .. "\n")
    if not written then
        fs.remove(dir, {recursive = true})
        return nil, write_err
    end
    local result, run_err = luals.run_script(home .. "/luna/format.lua", {request})
    if not result then
        fs.remove(dir, {recursive = true})
        return nil, run_err
    end
    for status, file in result.stdout:gmatch("([%a]+)\t([^\n]*)\n") do
        local entry = {status = status}
        if status == "ok" then
            entry.text = fs.read(names[file])
            local before = fs.read(file) or ""
            if not entry.text then
                entry.status = "parse"
            elseif internal.compile(before, "=fmt") and not internal.compile(entry.text, "=fmt") then
                entry.status, entry.text = "broken", nil
            end
        end
        results[file] = entry
    end
    fs.remove(dir, {recursive = true})
    for _, file in ipairs(files) do
        if not results[file] then
            return nil, t("LuaLS failed (exit code {code}): {output}", {code = tostring(result.code),
                output = (result.stderr or ""):match("[^\n]*$") or ""})
        end
    end
    return results
end

return format

-- luna fmt's driver (internals/specs/luna-fmt.md): one LuaLS formats every file
-- with luna's script (src/luals/format.lua), from a copy of what luna read
-- (so a file saved meanwhile is noticed, and any name works), and each
-- result is checked here before anyone writes it: it must be the same
-- program (luna.cmd.fmt.same).
local fs = require("@std.fs")
local same = require("luna.cmd.fmt.same")
local t = require("luna.cmd.lib.i18n")
local luals = require("luna.cmd.lib.luals")

local format = {}

-- Directories never formatted: build outputs and fetched sources at the
-- top of a walked directory, hidden ones anywhere.
local SKIP = { build = true, deps = true }

---The Lua files of `paths` (files as given, directories walked; absolute
---and sorted), without what `exclude` (patterns relative to `root`)
---leaves out; nil and a message for a path that is missing or neither a
---file nor a directory.
---@param paths string[]
---@param root? string
---@param exclude? string[]
---@return string[]? files
---@return string? message
function format.collect(paths, root, exclude)
  local excluded = require("luna.cmd.lib.exclude")
  local files, seen = {}, {}
  local function add(file)
    local absolute = fs.absolute(file)
    local rel = root and absolute and absolute:sub(1, #root + 1) == root .. "/" and absolute:sub(#root + 2)
    if absolute and not seen[absolute] and not (rel and excluded(rel, exclude)) then
      seen[absolute] = true
      files[#files + 1] = absolute
    end
  end
  for _, path in ipairs(paths) do
    local info = fs.stat(path)
    if not info then return nil, t("cannot read {path}", { path = path }) end
    if info.type == "file" then
      add(path)
    elseif info.type == "dir" then
      for entry in fs.walk(path, { hidden = false }) do
        if entry.err and entry.code ~= "loop" and entry.code ~= "not_found" then
          -- (a directory that cannot be read is no reason to format less in silence)
          return nil, entry.err
        elseif entry.type == "dir" and entry.depth == 1 and SKIP[entry.name] then
          entry:skip()
        elseif entry.type == "file" and entry.name:match("%.lua$") then
          add(entry.path)
        end
      end
    else
      return nil, t("{path} is not a file or a directory", { path = path })
    end
  end
  table.sort(files)
  return files
end

---A file's text in luna's style from its result (format.files'): the
---formatter's text (or the text read when it changed nothing), its
---leading requires sorted when the style says so (`luna`, the second
---result of luna.cmd.fmt.style.resolve).
---@param result {original: string, text?: string}
---@param luna {sort_requires: boolean}
---@return string
function format.final(result, luna)
  local text = result.text or result.original
  if luna.sort_requires then text = require("luna.cmd.fmt.requires")(text) end
  return text
end

-- Why a file was left alone: its code and its message (literal texts for
-- the catalogs' check).
local PROBLEMS = {
  parse = { "E0901", function(path) return t("{path}: does not parse: left as it is", { path = path }) end },
  broken = { "E0902", function(path)
    return t("{path}: formatted, it would not compile or would do something else: left as it is", { path = path })
  end },
  unstable = { "E0903", function(path)
    return t("{path}: formatting it again kept changing it: left as it is", { path = path })
  end },
}

---What a result's status says about a file luna fmt leaves alone (it does
---not parse, would not be the same program, does not settle): `{code,
---message}` naming the file as `path`, or nil for the other statuses.
---@param status string
---@param path string
---@return {code: string, message: string}?
function format.problem(status, path)
  local problem = PROBLEMS[status]
  return problem and { code = problem[1], message = problem[2](path) } or nil
end

-- The last line with text of a process's output.
local function last_line(text)
  local last
  for line in (text or ""):gmatch("[^\n]+") do
    if line:find("%S") then last = line end
  end
  return last or ""
end

---Formats `files` (paths) with `options` (luna.cmd.fmt.style's, for the
---formatter): for each file, by path, `{status, original, text, message}`:
---status "ok" (text: the formatted text), "unchanged", "parse" (it does
---not parse), "unstable" (no fixed point), "broken" (the result would not
---be the same program) or "unreadable" (message: why); `original` is the
---text luna read. nil and a message when LuaLS cannot run.
---@param files string[]
---@param options table<string, string>
---@return table<string, {status: string, original?: string, text?: string, message?: string}>? results
---@return string? message
function format.files(files, options)
  local results = {}
  if #files == 0 then return results end
  local home, err = luals.home()
  if not home then return nil, err end
  local dir, dir_err = fs.temp_dir()
  if not dir then return nil, dir_err end
  local lines, by_name, jobs = {}, {}, 0
  for key, value in pairs(options) do lines[#lines + 1] = key .. "=" .. value end
  table.sort(lines)
  lines[#lines + 1] = ""
  for i, file in ipairs(files) do
    local text, read_err = fs.read(file)
    if not text then
      results[file] = { status = "unreadable", message = read_err }
    else
      local input, output = dir .. "/" .. i .. ".lua", dir .. "/" .. i .. ".out"
      local ok, write_err = fs.write(input, text)
      if not ok then
        fs.remove(dir, { recursive = true })
        return nil, write_err
      end
      by_name[input] = { file = file, original = text, output = output }
      lines[#lines + 1] = input .. "\t" .. output
      jobs = jobs + 1
    end
  end
  if jobs > 0 then
    local request = dir .. "/request"
    local written, write_err = fs.write(request, table.concat(lines, "\n") .. "\n")
    if not written then
      fs.remove(dir, { recursive = true })
      return nil, write_err
    end
    local result, run_err = luals.run_script(home .. "/luna/format.lua", { request })
    if not result then
      fs.remove(dir, { recursive = true })
      return nil, run_err
    end
    -- (LuaLS's stdout is in text mode on Windows: its lines end in \r\n)
    for status, input in result.stdout:gmatch("([%a]+)\t([^\r\n]*)\r?\n") do
      local job = by_name[input]
      if job then
        local entry = { status = status, original = job.original }
        if status == "ok" then
          entry.text = fs.read(job.output)
          local verdict = entry.text and same(job.original, entry.text)
          -- nil: the file is no Lua 5.1 program, whatever the formatter
          -- made of it (an unclosed string, its rest dropped).
          if verdict == nil then
            entry.status, entry.text = "parse", nil
          elseif verdict == false then
            entry.status, entry.text = "broken", nil
          end
        elseif status == "unchanged" and same(job.original, job.original) == nil then
          entry.status = "parse"
        end
        results[job.file] = entry
      end
    end
    for _, job in pairs(by_name) do
      if not results[job.file] then
        fs.remove(dir, { recursive = true })
        return nil, t("LuaLS failed (exit code {code}): {output}", {
          code = tostring(result.code), output = last_line(result.stderr) })
      end
    end
  end
  fs.remove(dir, { recursive = true })
  return results
end

return format

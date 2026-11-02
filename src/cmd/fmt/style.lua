-- luna fmt's style (internals/specs/luna-fmt.md): the default (the prototype's,
-- strict as gofmt), the options a project may change in Luna.toml's [fmt]
-- (any of them, by EmmyLuaCodeStyle's names), the options as the
-- formatter takes them and as .editorconfig writes them.
local t = require("luna.cmd.lib.i18n")

local style = {}

-- Kinds of value: a list of words, a whole number, a boolean, blank lines
-- (keep, fixed(N), min(N), max(N)), or a number of spaces or keep.
local BOOL, WHOLE, LINES, SPACES = { "bool" }, { "whole" }, { "lines" }, { "spaces" }

-- Every option, in the order .editorconfig lists them: name, kind (a list
-- of words, or one of the kinds above) and the default.
style.OPTIONS = {
  { "indent_style", { "space", "tab" }, "space" },
  { "indent_size", WHOLE, 2 },
  { "tab_width", WHOLE, 2 },
  { "continuation_indent", WHOLE, 2 },
  { "max_line_length", WHOLE, 120 },
  { "quote_style", { "double", "single", "none" }, "double" },
  { "end_of_line", { "lf", "crlf", "cr", "auto" }, "lf" },
  { "detect_end_of_line", BOOL, false },
  { "insert_final_newline", BOOL, true },
  { "table_separator_style", { "comma", "semicolon" }, "comma" },
  { "trailing_table_separator", { "always", "never", "smart", "keep" }, "smart" },
  { "call_arg_parentheses", { "always", "keep", "remove", "remove_string_only", "remove_table_only" }, "always" },
  { "break_table_list", { "smart", "never", "lazy" }, "smart" },
  { "remove_call_expression_list_finish_comma", BOOL, true },
  { "space_around_table_field_list", BOOL, true },
  { "space_before_function_open_parenthesis", BOOL, false },
  { "space_before_function_call_open_parenthesis", BOOL, false },
  { "space_before_closure_open_parenthesis", BOOL, false },
  { "space_inside_function_call_parentheses", BOOL, false },
  { "space_inside_function_param_list_parentheses", BOOL, false },
  { "space_inside_square_brackets", BOOL, false },
  { "space_around_table_append_operator", BOOL, false },
  { "space_around_math_operator", { "true", "false", "no_space_asym" }, "true" },
  { "space_around_concat_operator", { "always", "none", "no_space_asym" }, "always" },
  { "space_around_logical_operator", BOOL, true },
  { "space_after_comma", BOOL, true },
  { "space_after_comma_in_for_statement", BOOL, true },
  { "space_before_inline_comment", SPACES, 1 },
  { "space_after_comment_dash", BOOL, false },
  { "align_continuous_assign_statement", { "true", "false", "when_extra_space" }, "false" },
  { "align_continuous_rect_table_field", { "true", "false", "when_extra_space" }, "false" },
  { "align_continuous_inline_comment", BOOL, false },
  { "align_function_params", BOOL, false },
  { "align_call_args", BOOL, false },
  { "align_array_table", { "true", "false", "contain_curly" }, "false" },
  { "align_if_branch", BOOL, false },
  { "line_space_after_function_statement", LINES, "fixed(2)" },
  { "line_space_around_block", LINES, "fixed(1)" },
  { "line_space_after_local_or_assign_statement", LINES, "max(2)" },
  { "line_space_after_if_statement", LINES, "max(2)" },
  { "line_space_after_for_statement", LINES, "max(2)" },
  { "line_space_after_while_statement", LINES, "max(2)" },
  { "line_space_after_do_statement", LINES, "max(2)" },
  { "line_space_after_repeat_statement", LINES, "max(2)" },
  { "line_space_after_expression_statement", LINES, "max(2)" },
  { "line_space_after_comment", LINES, "max(2)" },
  { "end_statement_with_semicolon", { "keep", "always", "never", "replace_with_newline", "same_line" }, "never" },
  { "remove_leading_zero_in_float", BOOL, false },
  { "keep_indents_on_empty_lines", BOOL, false },
  { "auto_collapse_lines", BOOL, false },
}

-- luna's own options (not the formatter's): never in .editorconfig.
style.LUNA = {
  { "sort_requires", BOOL, true },
}

local BY_NAME = {}
for _, list in ipairs({ style.OPTIONS, style.LUNA }) do
  for _, option in ipairs(list) do BY_NAME[option[1]] = option end
end

-- The largest whole number an option takes (columns, spaces, lines):
-- the formatter's own limits are those of a C int.
local MOST = 10000

-- Whether `value` is a whole number from `low` to MOST.
local function whole(value, low)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= MOST
end

-- Whether `value` is one of an option's values; nil and a message if not.
local function check_value(name, kind, value)
  if kind == BOOL then
    if type(value) ~= "boolean" then return nil, t("{key}: must be true or false", { key = name }) end
  elseif kind == WHOLE then
    if not whole(value, 1) then
      return nil, t("{key}: must be a whole number from 1 to 10000", { key = name })
    end
  elseif kind == SPACES then
    if value ~= "keep" and not whole(value, 0) then
      return nil, t("{key}: must be keep or a whole number of spaces up to 10000", { key = name })
    end
  elseif kind == LINES then
    local n = type(value) == "string" and (value:match("^fixed%((%d+)%)$") or value:match("^min%((%d+)%)$")
      or value:match("^max%((%d+)%)$"))
    if value ~= "keep" and not (n and #n <= 5 and whole(tonumber(n), 0)) then
      return nil, t("{key}: must be keep, fixed(N), min(N) or max(N), N up to 10000", { key = name })
    end
  else
    -- A list of words; "true"/"false" may be written as booleans.
    local word = type(value) == "boolean" and tostring(value) or value
    for _, allowed in ipairs(kind) do
      if word == allowed then return true end
    end
    return nil, t("{key}: must be one of {values}", { key = name, values = table.concat(kind, ", ") })
  end
  return true
end

---Checks `[fmt]` of Luna.toml: true and the table, or false and a message
---(`<key>: unknown key` for a name luna fmt does not have).
---@param value any
---@return boolean ok
---@return table|string table_or_message
function style.check(value)
  if type(value) ~= "table" then return false, t("must be a table") end
  for key, v in pairs(value) do
    if key == "exclude" then
      if type(v) ~= "table" then return false, "exclude: " .. t("must be an array of strings") end
      for _, item in ipairs(v) do
        if type(item) ~= "string" then return false, "exclude: " .. t("must be an array of strings") end
      end
    else
      local option = BY_NAME[key]
      if not option then return false, tostring(key) .. ": " .. t("unknown key") end
      local ok, message = check_value(key, option[2], v)
      if not ok then return false, message or "" end
    end
  end
  return true, value
end

---The style for `fmt` (a checked `[fmt]`, or nil): every option by name,
---as the formatter takes it (strings), and luna's own (`sort_requires`,
---a boolean).
---@param fmt? table
---@return table<string, string> options
---@return {sort_requires: boolean} luna
function style.resolve(fmt)
  fmt = fmt or {}
  local options = {}
  for _, option in ipairs(style.OPTIONS) do
    local value = fmt[option[1]]
    if value == nil then value = option[3] end
    options[option[1]] = type(value) == "number" and ("%d"):format(value) or tostring(value)
  end
  local luna = {}
  for _, option in ipairs(style.LUNA) do
    local value = fmt[option[1]]
    if value == nil then value = option[3] end
    luna[option[1]] = value
  end
  return options, luna
end

-- The first line of the .editorconfig luna writes: how it knows a file
-- is its own.
style.HEADER = "# Generated by luna from Luna.toml's [fmt]: change the style there (luna fmt rewrites this file)."

---The .editorconfig for `options` (style.resolve's), its keys in the
---order of style.OPTIONS.
---@param options table<string, string>
---@return string
function style.editorconfig(options)
  local lines = { style.HEADER, "", "[*.lua]" }
  for _, option in ipairs(style.OPTIONS) do
    lines[#lines + 1] = ("%s = %s"):format(option[1], options[option[1]])
  end
  return table.concat(lines, "\n") .. "\n"
end

return style

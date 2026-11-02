-- luna fmt's style (luna.cmd.fmt.style, internals/specs/luna-fmt.md): the
-- default, [fmt] over it, and the .editorconfig luna writes.
local test = require("@std.test")
local style = require("luna.cmd.fmt.style")

test("the default: the prototype's style, as the form chose it", function()
  local options, luna = style.resolve(nil)
  test.eq({ options.indent_size, options.max_line_length, options.quote_style, options.call_arg_parentheses,
      options.space_around_table_field_list, options.space_around_table_append_operator, options.end_of_line },
    { "2", "120", "double", "always", "true", "false", "lf" })
  test.eq(luna, { sort_requires = true })
end)

test("[fmt] over the default; every value a string for the formatter", function()
  local options, luna = style.resolve({
    indent_size = 4,
    align_if_branch = true,
    space_around_math_operator = false,
    sort_requires = false,
  })
  test.eq({ options.indent_size, options.align_if_branch, options.space_around_math_operator, options.quote_style },
    { "4", "true", "false", "double" })
  test.eq(luna.sort_requires, false)
end)

test(".editorconfig: luna's header, one [*.lua] section with every option", function()
  local text = style.editorconfig((style.resolve({ indent_size = 4 })))
  test.ok(text:find("^" .. style.HEADER:gsub("%p", "%%%0") .. "\n\n%[%*%.lua%]\n"), text)
  test.ok(text:find("\nindent_size = 4\n", 1, true), text)
  test.ok(not text:find("sort_requires", 1, true), "luna's own options stay out")
  local count = 0
  for _ in text:gmatch("\n[%w_]+ = ") do count = count + 1 end
  test.eq(count, #style.OPTIONS)
  test.ok(not text:find("root", 1, true), "no root = true: editors still read the directories above")
end)

test("numbers go up to 10000 and reach the formatter as whole numbers", function()
  for _, case in ipairs({
    { indent_size = 0 },
    { indent_size = 10001 },
    { max_line_length = 1e20 },
    { indent_size = 2.5 },
    { space_before_inline_comment = -1 },
    { space_before_inline_comment = 10001 },
    { line_space_after_function_statement = "fixed(10001)" },
    { line_space_after_function_statement = "max(99999999999999999999)" },
  }) do
    test.eq(style.check(case), false)
  end
  test.ok(style.check({ max_line_length = 10000, line_space_around_block = "min(10000)" }))
  test.eq(style.resolve({ max_line_length = 10000.0 }).max_line_length, "10000")
end)

test("table_separator_style has no values that change what a table means", function()
  test.eq(style.check({ table_separator_style = "none" }), false)
  test.eq(style.check({ table_separator_style = "only_kv_colon" }), false)
  test.ok(style.check({ table_separator_style = "semicolon" }))
end)

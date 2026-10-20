-- luna fmt's style (luna.cmd.fmt.style, docs/specs/luna-fmt.md): the
-- default, [fmt] over it, and the .editorconfig luna writes.
local style = require("luna.cmd.fmt.style")
local test = require("@std.test")

test("the default: the prototype's style, as the form chose it", function()
    local options, luna = style.resolve(nil)
    test.eq({options.indent_size, options.max_line_length, options.quote_style, options.call_arg_parentheses,
        options.space_around_table_field_list, options.space_around_table_append_operator, options.end_of_line},
        {"2", "120", "double", "always", "true", "false", "lf"})
    test.eq(luna, {sort_requires = true})
end)

test("[fmt] over the default; every value a string for the formatter", function()
    local options, luna = style.resolve({indent_size = 4, align_if_branch = true, space_around_math_operator = false,
        sort_requires = false})
    test.eq({options.indent_size, options.align_if_branch, options.space_around_math_operator, options.quote_style},
        {"4", "true", "false", "double"})
    test.eq(luna.sort_requires, false)
end)

test(".editorconfig: luna's header, root, one [*.lua] section with every option", function()
    local text = style.editorconfig((style.resolve({indent_size = 4})))
    test.ok(text:find("^" .. style.HEADER:gsub("%p", "%%%0") .. "\nroot = true\n\n%[%*%.lua%]\n"), text)
    test.ok(text:find("\nindent_size = 4\n", 1, true), text)
    test.ok(not text:find("sort_requires", 1, true), "luna's own options stay out")
    local count = 0
    for _ in text:gmatch("\n[%w_]+ = ") do count = count + 1 end
    test.eq(count, #style.OPTIONS + 1) -- and root
end)

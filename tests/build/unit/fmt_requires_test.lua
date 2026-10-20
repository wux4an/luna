-- luna fmt's sort_requires (luna.cmd.fmt.requires): a file's leading block
-- of `local x = require("m")` lines sorted by module, nothing else moved.
local sort = require("luna.cmd.fmt.requires")
local test = require("@std.test")

test("the leading block, after the opening comments, sorted by module; comments go with their line", function()
    test.eq(sort('-- a module\n\nlocal t = require("@std.test")\nlocal fs = require("@std.fs") -- files\n'
        .. 'local a = require("app.a")\n\nlocal x = 1\n'),
        '-- a module\n\nlocal fs = require("@std.fs") -- files\nlocal t = require("@std.test")\n'
        .. 'local a = require("app.a")\n\nlocal x = 1\n')
end)

test("only the first block; a bare require or any other line ends it", function()
    local text = 'local b = require("b")\nrequire("side.effect")\nlocal a = require("a")\n'
    test.eq(sort(text), text)
    test.eq(sort('local b = require("b")\nlocal a = require("a")\n\nlocal d = require("d")\nlocal c = require("c")\n'),
        'local a = require("a")\nlocal b = require("b")\n\nlocal d = require("d")\nlocal c = require("c")\n')
end)

test("nothing to sort: the same text, with or without its final newline", function()
    for _, text in ipairs({"", "print(1)", 'local a = require("a")\n', 'local a = require("a")\nlocal b = require("b")'}) do
        test.eq(sort(text), text)
    end
    test.eq(sort('local b = require("b")\nlocal a = require("a")'), 'local a = require("a")\nlocal b = require("b")')
end)

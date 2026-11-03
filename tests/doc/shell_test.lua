-- luna doc's shell code blocks (luna.cmd.doc.html): sh, bash, shell and zsh
-- are highlighted by html.shell, console sessions by html.console. Every
-- source character is escaped, and only a variable is highlighted in a
-- double-quoted string.
local test = require("@std.test")
local html = require("luna.cmd.doc.html")

test("a command, a double-quoted string with a variable, a comment", function()
  test.eq(html.shell('echo "a <b> $HOME" # note'),
    '<span class="tk-function">echo</span> <span class="tk-string">&quot;a &lt;b&gt; </span>'
    .. '<span class="tk-variable">$HOME</span><span class="tk-string">&quot;</span> '
    .. '<span class="tk-comment"># note</span>')
end)

test("inside double quotes only a variable is highlighted: no comment, flag or operator", function()
  local out = html.shell('echo "# -x | > && $1 ${2}"')
  test.ok(not out:find("tk-comment", 1, true), "a # in quotes is not a comment")
  test.ok(not out:find("tk-literal", 1, true), "a flag in quotes is not a flag")
  test.ok(not out:find("tk-operator", 1, true), "an operator in quotes is not one")
  test.ok(out:find('<span class="tk-variable">$1</span>', 1, true), "$1")
  test.ok(out:find('<span class="tk-variable">${2}</span>', 1, true), "${2}")
end)

test("single quotes hold no variable; an escaped dollar is not one", function()
  test.eq(html.shell("echo '$HOME' \"\\$HOME\""),
    '<span class="tk-function">echo</span> <span class="tk-string">&#39;$HOME&#39;</span> '
    .. '<span class="tk-string">&quot;\\$HOME&quot;</span>')
end)

test("keywords and operators by their place, the command after a separator, flags", function()
  local out = html.shell("if test -f x; then\n  ls --all | sort > out.txt && exit 0\nfi")
  test.ok(out:find('<span class="tk-keyword">if</span> <span class="tk-function">test</span>', 1, true), "if, test")
  test.ok(out:find('<span class="tk-operator">;</span> <span class="tk-keyword">then</span>', 1, true), "then")
  test.ok(out:find('<span class="tk-function">ls</span> <span class="tk-literal">--all</span>', 1, true), "ls --all")
  test.ok(out:find('<span class="tk-function">sort</span>', 1, true), "sort after a pipe")
  test.ok(out:find('<span class="tk-operator">&gt;</span> out.txt', 1, true), "a redirect and its file")
  test.ok(out:find('<span class="tk-keyword">fi</span>', 1, true), "fi")
end)

test("markup in a shell block is text: nothing from the source is raw HTML", function()
  local out = html.shell("echo '<script>alert(1)</script>' <img src=x>")
  test.ok(not out:find("<script", 1, true) and not out:find("<img", 1, true), "no raw tag")
  test.ok(out:find("&lt;script&gt;", 1, true), "escaped")
end)

test("a console session: the prompt and its command highlighted, the output plain", function()
  test.eq(html.console("$ luna build -O speed\nBuilt <out>\n$ echo 'a'"),
    '<span class="tk-prompt">$ </span><span class="tk-function">luna</span> build '
    .. '<span class="tk-literal">-O</span> speed\nBuilt &lt;out&gt;\n'
    .. '<span class="tk-prompt">$ </span><span class="tk-function">echo</span> '
    .. '<span class="tk-string">&#39;a&#39;</span>')
end)

test("a shell code block of a page is its own class and highlighted", function()
  local out = html.render("```zsh\nexport A=1\n```\n")
  test.ok(out:find('<pre class="code zsh"><code><span class="tk-keyword">export</span> A=1', 1, true), out)
end)

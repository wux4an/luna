-- L7xxx: annotations (warn): LuaLS's `---@` comments that are wrong.
return {
    {
        code = "L7001", name = "undefined-doc-name", group = "annotations",
        summary = "an annotation names a type nobody defines",
        explain = [===[
`---@param x Foo` with no `---@class Foo` or `---@alias Foo` anywhere.

```lua
---@param p Pointt
local function draw(p) end
```

```lua
---@param p Point
local function draw(p) end
```
]===],
    },
    {
        code = "L7002", name = "undefined-doc-class", group = "annotations",
        summary = "a class inherits from a class nobody defines",
        explain = [===[
`---@class B: A` where `A` does not exist.

```lua
---@class Dog: Animall
```

```lua
---@class Dog: Animal
```
]===],
    },
    {
        code = "L7003", name = "undefined-doc-param", group = "annotations",
        summary = "a `---@param` for a parameter the function does not have",
        explain = [===[
The annotation names a parameter that is not in the function's list.

```lua
---@param nme string
local function greet(name) end
```

```lua
---@param name string
local function greet(name) end
```
]===],
    },
    {
        code = "L7004", name = "duplicate-doc-param", group = "annotations",
        summary = "a parameter annotated twice",
        explain = [===[
Two `---@param` for one parameter: one is stale.

```lua
---@param a number
---@param a string
local function f(a) end
```

```lua
---@param a number
local function f(a) end
```
]===],
    },
    {
        code = "L7005", name = "duplicate-doc-field", group = "annotations",
        summary = "a class field annotated twice",
        explain = [===[
Two `---@field` with one name in a class.

```lua
---@class P
---@field x number
---@field x string
```

```lua
---@class P
---@field x number
```
]===],
    },
    {
        code = "L7006", name = "duplicate-doc-alias", group = "annotations",
        summary = "an alias or class defined twice",
        explain = [===[
Two definitions of one type name; one shadows the other.

```lua
---@alias Id string
---@alias Id integer
```

```lua
---@alias Id integer
```
]===],
    },
    {
        code = "L7007", name = "doc-field-no-class", group = "annotations",
        summary = "a `---@field` outside a class",
        explain = [===[
`---@field` belongs right after a `---@class`.

```lua
---@field x number
local p = {}
```

```lua
---@class Point
---@field x number
local p = {}
```
]===],
    },
    {
        code = "L7008", name = "circle-doc-class", group = "annotations",
        summary = "classes that inherit from each other",
        explain = [===[
`A: B` and `B: A`: inheritance in a circle.

```lua
---@class A: B
---@class B: A
```

```lua
---@class A
---@class B: A
```
]===],
    },
    {
        code = "L7009", name = "unknown-diag-code", group = "annotations",
        summary = "a `---@diagnostic` comment names no lint",
        explain = [===[
`---@diagnostic disable: <name>` takes lint names (`luna lint --list`).

```lua
---@diagnostic disable-next-line: unused-locals
```

```lua
---@diagnostic disable-next-line: unused-local
```
]===],
    },
    {
        code = "L7010", name = "unknown-cast-variable", group = "annotations",
        summary = "a `---@cast` of a variable that does not exist",
        explain = [===[
The cast names a variable not in scope.

```lua
---@cast vlaue string
```

```lua
---@cast value string
```
]===],
    },
    {
        code = "L7011", name = "unknown-operator", group = "annotations",
        summary = "an `---@operator` annotation for an operator Lua has not",
        explain = [===[
`---@operator` takes Lua's metamethod names (`add`, `sub`, `concat`…).

```lua
---@operator plus(Vec): Vec
```

```lua
---@operator add(Vec): Vec
```
]===],
    },
}

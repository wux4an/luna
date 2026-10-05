# Spec: `@std.class`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
(id `std-class`).

## Objective

Classes for Lua that read naturally, inherit metamethods, and that LuaLS
understands: one way to write object-oriented code across `@std` and
programs.

## API

```lua
local class = require("@std.class")

---@class Animal
---@field name string
local Animal = class("Animal")

function Animal:init(name) self.name = name end
function Animal:speak() return "..." end
function Animal:__tostring() return self.name end

---@class Dog: Animal
local Dog = class("Dog", Animal)

function Dog:init(name, breed)
    Dog.super.init(self, name)
    self.breed = breed
end
function Dog:speak() return "woof" end

local rex = Dog("Rex", "lab")        -- or Dog:new("Rex", "lab")
print(rex:speak(), tostring(rex), class.is_instance(rex, Animal))   --> woof Rex true
```

| Function | Result |
|---|---|
| `class(name, parent?)` | A class: calling it makes an instance (`init` runs) |
| `Class.super`, `Class.name` | The parent class; the name |
| `Class:include(mixin, ...)` | Copies a mixin's functions (not over the class's own) |
| `Class:property(name, get, set?)` | A computed field: reading `obj.name` calls `get(obj)`; writing calls `set` or raises |
| `class.is_instance(obj, Class)`, `class.of(obj)`, `class.is_class(x)` | Introspection (inheritance included) |

## Behavior

- Metamethods (`__tostring`, `__eq`, `__lt`, `__le`, `__add`…, `__call`,
  `__concat`) defined on a class apply to its instances and are inherited.
- Single inheritance; mixins for shared behavior.
- Instances are plain tables with a metatable: `pairs` shows their fields.
- No `__gc` on tables in Lua 5.1: classes do not promise finalizers.

## LuaLS

The annotation pattern above is the documented way: `---@class Dog:
Animal` on the local that receives `class(...)`, and fields annotated on
the class. `class()` is annotated to return a table that LuaLS refines
with that `---@class`. The example above is checked with LuaLS while the
module is written (no warnings), as `@std.template`'s output was.

## Technical design

Pure Lua. A class is a table used as the instances' metatable; `__index`
goes to the class (and through it to the parent chain, flattened on
`init` of the subclass for speed); properties use an `__index` function
only on classes that define one.

## Testing strategy

`tests/std/class_test.lua`: construction, `init` chains, `super`,
metamethod inheritance, mixins (not overriding), properties
(get/set/read-only), `is_instance` across levels, `tostring` of classes
and instances. Runs as a binary.

## Success criteria

1. A three-level hierarchy dispatches methods and metamethods correctly.

## Decisions

1. `Dog.super.init(self, ...)` instead of a magic `self:super()`: it is
   explicit and LuaLS follows it.

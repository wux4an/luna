# Spec: `@std.class`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-class`).

## Objective

Classes for Lua that read naturally, inherit metamethods, and that LuaLS
understands: one way to write object-oriented code across `@std` and
programs.

## API

```lua
local class = require("@std.class")

---@class Animal: std.class.Class
---@field name string
---@overload fun(name: string): Animal
local Animal = class("Animal")

function Animal:init(name) self.name = name end
function Animal:speak() return "..." end
function Animal:__tostring() return self.name end

---@class Dog: Animal
---@field breed string
---@overload fun(name: string, breed: string): Dog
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

The annotation pattern above is the documented way: the root class
declares `---@class Animal: std.class.Class` (so `super`, `new`,
`include` and `property` are known), a subclass `---@class Dog: Animal`,
fields are annotated on the class, and `---@overload fun(...): Dog`
types the instances made by calling it (without it they are `any`). The example above is checked with LuaLS while the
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
2. A class is a proxy (an empty table) in front of two hidden tables:
   its fields (chained to the parent's, so method lookup stays a table
   lookup) and the instances' metatable (with the metamethods). Every
   assignment to the class goes through the proxy, so a metamethod or a
   property defined on a parent at any time reaches its subclasses, while
   a subclass's own definitions are kept. `getmetatable(obj)` is that
   hidden metatable: use `class.of(obj)` for the class.
3. `name` and `super` cannot be reassigned; reading them on an instance
   reads the instance's own fields (an instance's `name` is not the
   class's).
4. Checked with LuaLS: the example has no warnings, and a misspelled
   field of an instance is reported.

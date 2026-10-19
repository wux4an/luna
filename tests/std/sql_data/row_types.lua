-- @std.sql's row types as LuaLS sees them (luals.sh): a line marked
-- `expect: <code>` must get that diagnostic, and no other line any.
local sql = require("@std.sql")

---@class User
---@field id integer
---@field email string
---@field age integer?

---@type std.sql.Table<User>
local users = sql.table("users", {id = sql.id(), email = sql.text(), age = sql.integer{null = true}})

local db = assert(sql.open("sqlite::memory:", {schema = {users}}))

local found = assert(db:find(users, 1))
---@type string
local email = found.email
---@type integer
local wrong = found.email -- expect: assign-type-mismatch

local list = assert(db:all(users:where{["age >"] = 3}:order("-id"):limit(2)))
---@type integer
local wrong_too = list[1].email -- expect: assign-type-mismatch

local first = assert(db:first(users:with("posts")))
---@type integer
local id = first.id
local missing = first.nope -- expect: undefined-field

local upserted = assert(db:upsert(users, {email = "a"}, {on = "email"}))
---@type integer
local wrong_three = upserted.email -- expect: assign-type-mismatch

print(email, wrong, wrong_too, id, missing, wrong_three)

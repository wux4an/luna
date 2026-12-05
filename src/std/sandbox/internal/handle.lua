---@meta

-- The types of @std.sandbox's native core (internal: nothing here is public).

---What the native core gives for a box (internal).
---@class std.sandbox.Handle
---@field call fun(self: std.sandbox.Handle, op: string, ...: any): ...
---@field wait_call fun(self: std.sandbox.Handle, op: string, ...: any): ...
---@field memory fun(self: std.sandbox.Handle): number
---@field interrupt fun(self: std.sandbox.Handle)
---@field close fun(self: std.sandbox.Handle)

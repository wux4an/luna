# Spec: `@std` round 5 — GUI (capability map)

Status: **draft** (map under review; module specs not written yet). Index:
[`std-maps.md`](std-maps.md).

## Objective

Desktop windows for prototypes and tools, as easy as `cli` is for the
terminal, without giving up the single static binary: `@std.gui`, an
immediate-mode API on **Nuklear**, rendered on the **CPU**, talking to the
display server directly.

## Capability map

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `gui-raster` | CPU rasterizer: Nuklear's draw commands (rectangles, lines, circles, text, images) into a pixel buffer, with anti-aliasing | std-bytes | N |
| `gui-font` | TrueType fonts (stb_truetype) with an embedded default font, glyph cache | gui-raster | N |
| `gui-x11` | A window over the **X11 protocol spoken directly on its socket** (no libX11): create, map, events (keys, mouse, resize, close), present the buffer (MIT-SHM or PutImage); works on Wayland through XWayland | std-async | N |
| `gui-core` | `@std.gui`: windows, the frame loop, Nuklear widgets exposed to Lua (`gui.button("Save")`, layouts, inputs, sliders, lists, trees, menus, images), styles and themes | gui-raster, gui-font, gui-x11 | M |

Build order: raster → font → x11 → core.

## Decisions (taken with the user)

1. **Option 1**: static, CPU-rendered, no GPU and no system libraries.
2. **Nuklear** (public domain/MIT) for widgets; stb_truetype (public
   domain) for fonts; both fetched through `scripts/deps.lock`.
3. Named `gui`, generic like `cli`.

## Later (not this round)

- Wayland natively (`wl_shm`), Win32/GDI and Cocoa backends (with those
  targets).
- A GPU backend (sokol) for programs that accept a dynamic binary.
- A web backend (the UI served over `http`/`websocket`).

## Assumptions (to settle in the module specs)

1. Immediate mode: each frame the program describes the UI; state lives
   in Lua variables. Retained helpers (forms bound to tables) come on top.
2. The frame loop runs inside `@std.async`, so a GUI program can also do
   network or file work without threads.
3. Target: 60 fps for typical tool UIs on a CPU; redraw only on events
   when nothing animates.

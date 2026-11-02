# Plan: `luna --explain` drawn on the terminal

Spec: [`internals/specs/explain-render.md`](../../internals/specs/explain-render.md).
Side mission between lint's T8 and its checkpoint (the user, 2026-10-19).

1. `luna.cmd.lib.highlight`: Lite XL's tokenizer and Lua rules, adapted.
2. `luna.cmd.lib.markdown`: the renderer over @std.markdown's tree.
3. `luna --explain` through it on a terminal, raw when piped.
4. Tests (unit, pty), spec, adversarial review.

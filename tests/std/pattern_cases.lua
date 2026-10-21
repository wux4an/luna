-- Glob cases shared by pattern_test.lua and pattern_embed_test.lua: a
-- pattern and the files of tests/std/pattern_data/ it matches.
return {
  { "*.c", { "a.c" } },
  { "*.{c,h}", { "a.c", "b.h" } },
  { "**/*.c", { "a.c", "src/deep/z.c", "src/x.c" } },
  { "src/**", { "src/deep/z.c", "src/x.c", "src/y.h" } },
  { "src/**/*.h", { "src/y.h" } },
  { "?.c", { "a.c" } },
  { "[ab].*", { "a.c", "b.h" } },
  { "[!ab].*", { "c.txt" } },
  { "{src,docs}/*.{c,md}", { "docs/readme.md", "src/x.c" } },
  { ".*", { ".hidden.c" } },
  { "src/.secret/*", { "src/.secret/k.c" } },
  { "odd\\[1\\].txt", { "odd[1].txt" } },
  { "src/*/z.c", { "src/deep/z.c" } },
  { "**/deep/**", { "src/deep/z.c" } },
  { "{a.c,src/{x.c,deep/z.c}}", { "a.c", "src/deep/z.c", "src/x.c" } },
}

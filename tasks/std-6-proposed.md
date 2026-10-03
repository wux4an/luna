# Spec: proposed round 6 — native interop, images, data analysis (capability map)

Status: **proposal** (from the user's notes in the decision form; open
questions below must be answered before this becomes a map). Index:
[`std-maps.md`](std-maps.md).

## Objective

The user's goal: match Python where it matters and beat it — compiled,
faster, lighter, easier. The three gaps that keep people on Python are
calling native libraries, image processing, and array/dataframe work.

## Capability map (proposal)

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `std-ffi` | Call C from Lua: declare functions and structs (C syntax), pass numbers, strings, buffers and callbacks | std-cc, std-bytes, std-int64 | M |
| `std-image` | A capable image library (PIL-like): decode/encode PNG, JPEG, GIF, WebP, BMP; resize, crop, rotate, filters, color spaces, drawing, text | std-bytes, gui-font | N |
| `std-array` | Numeric n-dimensional arrays (numpy-like): typed storage, broadcasting, vectorized math, reductions, slicing, linear algebra basics | std-bytes | N |
| `std-frame` | Dataframes (pandas-like) on `array`: columns, filters, group-by, joins, CSV/JSON/SQLite in and out | std-array, std-csv, std-sqlite | M |

## Open questions

1. **FFI and static binaries.** Luna's binaries are static musl, where
   `dlopen` does not exist; `luna` itself is static too. So FFI cannot
   load `.so` files at run time. What Luna *can* do, uniquely, is compile
   C itself:
   - declarations and C sources/static libraries are compiled **into the
     binary by `luna build`** (bindings generated from the declarations);
   - under `luna run`, a program that uses `ffi` is built transparently
     (cached) and run as a binary.
   Is that the FFI you want, or do you need loading system `.so` files
   (which means dynamic binaries for those programs)?
2. **numpy/pandas as `@std` or as official packages?** They are large.
   Option: official packages (maintained with Luna, installed with
   `luna add`) once dependencies exist, keeping `@std` lean. Or `@std` to
   be batteries-included from day one.
3. **Image scope.** stb_image (decode) + stb_image_write (encode) cover
   PNG/JPEG/GIF/BMP; WebP and the heavier operations (resampling filters,
   color management) need libwebp and more code. PIL-level is a large
   project; it may deserve its own round after `array` (images are
   arrays).

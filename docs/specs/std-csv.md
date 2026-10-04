# Spec: `@std.csv`

Status: **draft**. Map: [`tasks/std-2-text.md`](../../tasks/std-2-text.md)
(id `std-csv`).

## Objective

CSV per RFC 4180 and the dialects people actually send (semicolons,
tabs, LF line ends): whole files or row by row for big ones, with records
by header name.

## API

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode('name,age\n"Doe, J.",42\n'))
--> {{"name", "age"}, {"Doe, J.", "42"}}
local people = assert(csv.decode(text, {header = true}))
--> {{name = "Doe, J.", age = "42"}}

for row, err in csv.rows(assert(fs.open("big.csv")), {header = true}) do
    if err then error(err) end
    print(row.name)
end

csv.encode({{"a", "b,c"}, {"1", 'say "hi"'}})   --> 'a,"b,c"\r\n1,"say ""hi"""\r\n'
csv.encode(people, {header = {"name", "age"}})
```

| Function | Result |
|---|---|
| `csv.decode(text, opts?)` | Rows (lists of strings), or records with `opts.header`; `nil, message, "invalid"` with line and column |
| `csv.rows(source, opts?)` | Iterator over rows (or records) of a string, an open `@std.fs` file or any `read`-able object; errors are yielded as `nil, message` items |
| `csv.encode(rows, opts?)` | Text; rows are lists, or records with `opts.header` (the field order) |
| `csv.writer(file, opts?)` | `:write(row)` per row to an open file (streaming encode) |

Options: `delimiter` (`","`; any single byte, e.g. `";"`, `"\t"`),
`quote` (`'"'`), `header` (`true` to read the first row as names; a list
to name the fields, when decoding headerless data or when encoding
records), `strict` (rows must have the header's field count), `crlf`
(encode line ends; default `true`, as RFC 4180), `bom` (decode skips a
UTF-8 BOM; encode writes one when `true`, for spreadsheets).

## Behavior

- Quoted fields may contain delimiters, quotes (`""`) and line breaks;
  `\r\n`, `\n` and `\r` end records outside quotes.
- Values are strings: CSV has no types.
- Errors: an unterminated quoted field, a quote inside an unquoted field,
  text after a closing quote, and (with `strict`) a wrong field count —
  each with line and column.
- `encode` quotes a field only when needed (delimiter, quote, line break,
  leading/trailing space), so output is minimal and deterministic.

## Technical design

Lua module; one state machine shared by `decode` and `rows`, fed by
chunks (so `rows` reads big files with constant memory).

## Testing strategy

`tests/std/csv_test.lua`: RFC 4180 examples, the csv-spectrum test suite
cases (adapted into the test), every dialect option, BOMs, records with
headers, streaming through a temporary file with fields that cross chunk
boundaries, every error with its position; `decode(encode(x)) == x` for
random rows. Runs as a binary on the three targets.

## Success criteria

1. The csv-spectrum cases pass and round trips are exact.

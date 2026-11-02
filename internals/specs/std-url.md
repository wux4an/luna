# Spec: `@std.url`

Status: **done** (2026-10-08). Round 4 (map: tasks/archive/std-maps/std-4-network.md);
`@std.http` builds on it.

## Objective

URLs as browsers parse them: the WHATWG URL Standard, so what a user
pastes, what a server receives and what a client sends mean the same
thing everywhere. Parse, resolve relative references, build, and work
with query strings and percent-encoding, in plain Lua.

## API

```lua
local url = require("@std.url")

local u = assert(url.parse("HTTPS://ana:pw@Example.COM:443/a/./b/../c?x=1#top"))
u.href       --> "https://ana:pw@example.com/a/c?x=1#top"
u.scheme     --> "https"
u.username   --> "ana"          u.password --> "pw"
u.hostname   --> "example.com"  ("[::1]" for IPv6)
u.port       --> nil            (the scheme's default is dropped; else a number)
u.host       --> "example.com"  (hostname and ":port" when there is one)
u.path       --> "/a/c"
u.query      --> "x=1"          (nil without "?")
u.fragment   --> "top"          (nil without "#")
u.origin     --> "https://example.com"
tostring(u) == u.href

url.parse("../d?y", "https://example.com/a/b/c")   -- relative to a base
url.resolve("https://example.com/a/b", "../x")     --> "https://example.com/x"
url.build({scheme = "https", hostname = "example.com", path = "/a b", query = {q = "lua"}})
--> "https://example.com/a%20b?q=lua"

url.query.parse("a=1&b=2&a=3")   --> {a = {"1", "3"}, b = "2"}
url.query.pairs("a=1&b=&a=3")    --> {{"a", "1"}, {"b", ""}, {"a", "3"}}
url.query.encode({q = "a b", tag = {"x", "y"}})    --> "q=a+b&tag=x&tag=y" (keys sorted)
url.encode("a b/c")              --> "a%20b%2Fc"   (a component)
url.decode("a%20b")              --> "a b"
```

## Behavior

- `parse` is the URL Standard's basic URL parser: special schemes
  (`http`, `https`, `ws`, `wss`, `ftp`, `file`), `\` as `/` in them,
  dot segments, default ports dropped, hosts lowercased, IPv4 in every
  form the standard accepts (`0x7f.1`, `2130706433`), IPv6 compressed as
  RFC 5952 says, opaque hosts and paths for other schemes, percent-encode
  sets per component. Failure is `nil, message, "invalid"`.
- Non-ASCII hosts: the part of UTS #46 (IDNA) that needs no table —
  full-width forms to ASCII, the ideographic dots, ignored code points
  dropped (soft hyphen, zero-width space…), disallowed ones refused
  (U+FFFD, noncharacters, C1 controls) — then lowercase and NFC
  (`@std.utf8`) and punycode per label (`xn--`, which must round-trip).
  The rest of the mapping (NFKC, which `@std.utf8` lacks) is not
  included, and a host with a code point NFKC would change (compatibility
  forms: superscripts, circled digits, letterlike symbols, ligatures,
  small and half-width forms, mathematical letters…) or a joiner is
  refused instead of guessed. One of the standard's 819 cases maps such a
  host and is excluded by name, with the reason.
- `url.build` assembles an href from parts and parses it: what it returns
  is always what `parse` would give back. `query` is a string or a table
  (`url.query.encode`).
- Query strings are `application/x-www-form-urlencoded` (the standard's
  serializer: `+` for spaces). `query.parse` gives a string for a key seen
  once and a list for a repeated one; `query.pairs` keeps every pair in
  order.

## Technical design

Pure Lua (`src/std/url/url.lua`): the standard's state machine, one
function per state, the percent-encode sets as tables of bytes, IPv4 and
IPv6 parsers and serializers, punycode. Depends on `@std.utf8` (only for
non-ASCII hosts) and nothing native.

## Testing strategy

`tests/std/url_test.lua`: the web-platform-tests' `urltestdata.json`
(pinned in scripts/deps.lock through servo's rust-url, which carries it,
into `build/testdata/url/`), every case compared component by component;
the excluded cases listed with their reason. Punycode against
`punycode_tests.json`. Plus the API above: resolve, build, query and
encode. Runs as a binary on the three targets.

## Success criteria

1. Every case of `urltestdata.json` passes, except the one IDNA mapping
   case listed with its reason (818 of 819).
2. `url.build(parts)` round-trips through `url.parse`.

## Decisions

1. WHATWG URL, not RFC 3986: it is what browsers, Node and Go's newer
   code follow, and the HTTP client and server must agree with browsers.
2. Pure Lua: no C library is needed, and a binary that uses `@std.url`
   only links `@std.utf8` besides.
3. No setters (`u.path = …`): a URL is a value; `url.build` and
   `url.parse(relative, base)` make new ones.
4. The test data is the web-platform-tests' cases as servo's rust-url
   carries them (v2.5.4): their path set does not encode `^` yet, and
   this module follows them.
5. Invalid UTF-8 in the input becomes U+FFFD before parsing, one per
   error as the Encoding Standard decodes (an overlong "/" is three): a
   byte that is not a scalar value never moves a delimiter or the host.
   Found by the adversarial review, with:
6. Components are built in buffers (linear time; a 400 KB `data:` URL
   parses at once); a non-ASCII host label longer than 63 code points is
   refused (punycode's time grows with it, and DNS cannot carry it).
7. `url.build` takes `path` and `fragment` as literal text (every `%`
   encoded) and never lets a part change another: a hostname must parse
   as a host by itself, a path cannot become one, a special scheme needs
   a hostname; a bad port, or a username without a hostname, raises.
8. `url.encode` and `url.query.encode` work on bytes (any string
   round-trips through `url.decode`); `query.encode` takes numeric keys,
   and refuses values that are not strings, numbers or booleans and a
   table that mixes pairs and names. `url.punycode_encode` and
   `url.punycode_decode` are public (nil for what is not valid).

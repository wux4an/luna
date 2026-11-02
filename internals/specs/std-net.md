# Spec: `@std.net`

Status: **done** (2026-10-07). Decided with the user (2026-10-07): one table per
protocol, DNS through the system's resolver on a thread, and the whole of
networking below HTTP ("que sea net completo"). Round 4 (map:
tasks/archive/std-maps/std-4-network.md); `@std.tls` and `@std.http` are built on it.

## Objective

Sockets in a few obvious lines: TCP, Unix and UDP clients and servers,
DNS, and IP addresses and networks as values. Every call that waits has
the same signature in a task and out of one: with @std.async loaded the
other tasks run meanwhile, without it the call blocks as any other
@std call does. Nothing needs to know how sockets work in C (blocking
modes, `EAGAIN`, `SIGPIPE`, address families).

## API

```lua
local net = require("@std.net")

-- TCP
local conn = assert(net.tcp.connect("example.com", 80, {timeout = 5}))
conn:write("GET / HTTP/1.0\r\nHost: example.com\r\n\r\n")
local status = conn:read_line()             -- "HTTP/1.0 200 OK" (no "\r\n")
local body = conn:read_all()
conn:close()

local server = assert(net.tcp.listen("*", 8080))       -- every interface, IPv4 and IPv6
while true do
    local client = assert(server:accept())
    async.spawn(function()
        local line = client:read_line()
        while line do client:write(line .. "\n") line = client:read_line() end
        client:close()
    end)
end

-- Unix
local u = assert(net.unix.connect("/run/app.sock"))
local s = assert(net.unix.listen("/tmp/app.sock", {mode = "0660"}))
local a = assert(net.unix.listen("@app"))   -- Linux's abstract namespace
local d = assert(net.unix.bind("/tmp/log.sock"))       -- datagrams

-- UDP
local sock = assert(net.udp.bind("0.0.0.0", 5353, {reuse_port = true}))
sock:join("224.0.0.251")                    -- multicast
local data, host, port = sock:receive_from({timeout = 1})
sock:send_to("answer", host, port)
local client = assert(net.udp.connect("127.0.0.1", 9000))   -- a default peer
client:send("ping")

-- DNS
local addresses = assert(net.resolve("example.com"))   -- {"2606:2800::1", "93.184.216.34"}
local name = net.reverse("127.0.0.1")                  -- "localhost"
net.hostname()

-- Addresses and networks
local ip = assert(net.ip("2001:db8::1"))
ip.version, tostring(ip), ip:is_private(), ip == net.ip("2001:DB8:0::1")
local lan = assert(net.cidr("192.168.0.0/16"))
lan:contains("192.168.4.2"), lan.prefix, tostring(lan.network)
for _, iface in ipairs(net.interfaces()) do print(iface.name, iface.addresses[1]) end
```

### Connections (TCP and Unix streams)

| Method | Result |
|---|---|
| `conn:read(n?, opts?)` | up to `n` bytes (what has arrived, at least one); `nil` at the end |
| `conn:read_exact(n, opts?)` | exactly `n` bytes; `nil, message, "closed"` if the peer ends first |
| `conn:read_line(opts?)` | the next line without `"\n"` or `"\r\n"`; `nil` at the end; `"too_long"` past `opts.max` (default 64 KiB) |
| `conn:read_all(opts?)` | everything until the peer closes; `"too_long"` past `opts.max` (default 64 MiB) |
| `conn:lines(opts?)` | an iterator of lines (in a task, call it by hand: Lua 5.1 cannot wait in a `for` iterator) |
| `conn:write(data, opts?)` | `true` once all of `data` is sent |
| `conn:shutdown("read" \| "write" \| "both")` | half-close: the peer reads the end |
| `conn:close()` | idempotent; also when collected |
| `conn:local_address()`, `conn:remote_address()` | host, port (Unix: the path) |
| `conn:set(opts)` | `nodelay`, `keepalive` (seconds or `false`), `linger` |
| `conn:fd()` | the descriptor, for modules that wrap a connection (@std.tls) |

`opts.timeout` (seconds) bounds one call: `nil, message, "timeout"`, and
the connection stays usable. Reads are buffered: a `read_line` followed by
a `read` returns what came after the line.

### Servers

`net.tcp.listen(host, port, opts)` and `net.unix.listen(path, opts)`:
`server:accept(opts?)` returns the next connection, `server:address()`
the host and port actually bound (port `0` picks one), `server:close()`.
Options: `backlog` (128), `reuse_port`, `v6_only` (TCP: `"*"` or `"::"`
is dual stack unless it is set), `mode` (Unix: the socket file's
permissions), and `replace` (Unix: remove a stale socket file left by a
dead server; on by default, never removes anything that is not a socket).

### Datagrams (UDP and Unix)

`net.udp.bind(host, port, opts)` (`host` `"*"` for every interface),
`net.udp.connect(host, port)` (a default peer), `net.unix.bind(path)`:
`send_to(data, host, port)` / `send_to(data, path)`, `receive_from(opts?)`
→ `data, host, port` (Unix: `data, path`), `send`/`receive` with a
default peer, `join(group, interface?)` and `leave` for multicast (the
interface by name, like `"eth0"`), options `broadcast`, `multicast_ttl`,
`multicast_loop`, `multicast_interface`, `reuse_port`. A socket bound to
`"*"` is dual stack and reports IPv4 peers as IPv4 addresses.
A datagram larger than `opts.max` (default 64 KiB, at most 16 MiB) is
cut, and `receive_from` says so with `"truncated"` after its other
results.

### DNS

`net.resolve(host, opts)` → the addresses as strings (IPv6 first, as the
system orders them), or `nil, message, code`; `opts.family` (`"ipv4"`,
`"ipv6"`), `opts.timeout`. `net.reverse(ip)` → a name. Literal
addresses never reach the resolver. `net.hostname()` → this machine's
name.

### Addresses and networks

`net.ip(text)` → an address value (IPv4, IPv6, IPv4-mapped IPv6), or
`nil, message, "invalid"`: `.version` (4 or 6), `tostring` (canonical:
RFC 5952 for IPv6), `==` and `<`, `:bytes()` (4 or 16 bytes),
`:is_loopback()`, `:is_private()`, `:is_link_local()`, `:is_multicast()`,
`:is_unspecified()`, `:is_global()`. `net.cidr(text)` → a network:
`.network`, `.prefix`, `.version`, `:contains(ip or text)`, `:broadcast()`
(IPv4), `tostring`. `net.interfaces()` → `{name, up, loopback,
addresses = {"192.168.1.10/24", "fe80::1/64"}}` per interface.

## Behavior

- **Errors** follow the convention: `nil, message, code` for what can
  fail at run time, with codes `not_found` (no such host),
  `refused`, `timeout`, `unreachable`, `reset`, `closed`,
  `address_in_use`, `unavailable` (an address this system cannot use,
  like `::1` without IPv6), `permission`, `too_long`, `invalid`; wrong
  arguments raise. The network codes are mapped in `src/std/errors.h`,
  so every module reports a refused or reset connection the same way.
- **Closing while waiting**: epoll forgets a closed descriptor without
  waking its waiter, so `close()` shuts the socket down first (which wakes
  a task waiting on it, with `"closed"`) and that task closes it.
- **Connecting** to a name tries its addresses as RFC 8305 (happy
  eyeballs) does: IPv6 first, the next address 250 ms later if the first
  has not answered, the first to connect wins and the rest are closed.
  `opts.timeout` bounds the whole connect, DNS included.
- **No signals**: writes never raise SIGPIPE (`MSG_NOSIGNAL`); a closed
  peer is `nil, message, "closed"`.
- **Waiting**: with @std.async loaded (never required by net) every wait
  is an `async.readable`/`writable`/`ready`; without it, `poll` in C. A
  cancelled task's connect closes its sockets.
- **DNS** runs `getaddrinfo`/`getnameinfo` on a thread of the core (musl:
  `/etc/hosts`, `/etc/resolv.conf`), at most 16 lookups at once (the
  others wait). A lookup cannot be interrupted: a cancelled or timed-out
  wait returns, and the thread finishes on its own.
- **Descriptors** are close-on-exec, and closed when the object is
  collected; a closed object's methods return `nil, message, "closed"`.

## Technical design

- Native core (`@std.net.native`, `src/std/net/native.c`): non-blocking
  sockets (create, connect, bind, listen, accept, recv, send, shutdown,
  options, addresses), `poll` for waits without async, the DNS threads
  (results through an eventfd, a request freed by whichever of the thread
  and its handle ends last), `inet_pton`/`inet_ntop`, `getifaddrs`.
- `net.lua`: the API, buffering, lines, happy eyeballs, timeouts, and the
  choice between async's waits and the core's `poll`.
- Every C buffer and length is checked: a peer controls what arrives, so
  line and message limits are enforced before anything grows.

## Testing strategy

`tests/std/net_test.lua`, over loopback only (no test needs the internet
or a DNS server): TCP clients and servers in tasks and without async,
partial reads, `read_line` limits, `read_exact` at the end, half-close,
timeouts that leave the connection usable, `refused`, many connections at
once, happy eyeballs against a listener on one family, Unix paths and the
abstract namespace, stale socket files, datagrams with truncation, UDP
multicast on loopback when the system allows it (skipped with a reason
otherwise), `resolve("localhost")`, literal addresses, IP and CIDR
parsing against RFC 5952 and RFC 4291 examples, `interfaces()` showing
`lo`. IPv6 tests are skipped with a reason when `::1` cannot be bound.
Runs as a binary on the three targets.

## Boundaries

- Always: limits on everything a peer controls; close what a failed or
  cancelled call opened.
- Ask first: a resolver of our own, raw sockets, socket activation
  (systemd), anything that needs root.
- Never: TLS here (`@std.tls`), HTTP here (`@std.http`).

## Success criteria

1. A TCP echo server and 100 clients in tasks finish in well under a
   second on loopback.
2. A program without @std.async uses the same calls, blocking.
3. No call can make the process die of SIGPIPE or grow a buffer without
   a limit.

## Decisions

1. One table per protocol (`net.tcp`, `net.unix`, `net.udp`), host and
   port as separate arguments (the user's choice).
2. DNS: the system's resolver (`getaddrinfo`) on a core thread, not a
   resolver of our own (the user's choice).
3. The whole of networking below HTTP in the first version (the user's
   choice): TCP, Unix (streams, datagrams, abstract), UDP (multicast),
   DNS (forward and reverse), IP/CIDR, interfaces.

### Taken during implementation

4. The read buffer is a list of the chunks received, and a line is
   searched once per byte: a peer that sends small pieces costs linear
   time (an adversarial review measured 47 s of CPU for an 8 MiB
   `read_exact` with the first design).
5. After `too_long` the connection is in the middle of a line: close it
   (HTTP answers 431 and closes). Sizes and limits are whole positive
   numbers; others are argument errors.
6. An error `recv` meets after returning data is kept for the next call:
   the kernel reports it once, so a reset after a whole number of pieces
   would read as the end. A reset seen while checking a connect is kept
   the same way: the connection was made and what came first is read.
7. A kernel's `ETIMEDOUT` on an open connection is `"reset"`;
   `"timeout"` is only a wait that ran out (the connection stays usable).
   Out of descriptors is `"limit"`, out of memory `"memory"`.
8. Writes of several tasks on one connection go one after the other
   (a mutex of @std.async when it is loaded); two tasks reading one
   connection at once is a programming error (it raises).
9. Without @std.async, a signal interrupts `poll` and returns to Lua, so
   a @std.signal handler runs while a call waits; the call then waits for
   the time left.
10. At most 256 lookups wait for a DNS thread (each holds an eventfd);
    more is `"busy"`. A lookup whose handle was collected is skipped.
11. `is_global` is false for forms that can carry an IPv4 address or are
    not routed as themselves (IPv4-compatible, NAT64, 6to4, SIIT, IETF
    assignments, site-local, the 6to4 relay); addresses with a NUL byte
    are invalid.
12. A Unix socket file is known by its absolute path and identity
    (device and inode) from the moment it is bound: `close` removes it
    only while it is still that socket (a chdir, a file put in its place,
    another server that bound the path after ours was removed: all left
    alone). A stale file is replaced only when a connect to it is
    refused and it is still the file probed; a live server (busy, of
    another kind, another user's) never loses its path. `mode` is set
    under a umask that keeps the file private until `chmod` (on that same
    socket file, never through a symlink). Found by the second review.
13. A write's timeout covers the wait for another task's write too; on a
    dual-stack socket the multicast options apply to IPv4 datagrams as
    well; `send_to`'s DNS is bounded by its timeout; a `"\r"` before the
    `"\n"` does not count toward a line's `max`; `recvfrom` keeps one
    buffer per socket.
14. Paths that start with `"@"` are Linux's abstract namespace (use
    `"./@name"` for a file). An abstract name has no permissions: any
    local user can connect to it or take it first; a path in a private
    directory is the choice when that matters.
15. Without @std.async, a signal that arrives after the program's last Lua
    instruction but before `poll` starts would only mark itself and arm
    the hook that runs its handler, and `poll` would then block over it
    (the bootstrap's test runs met it). @std.signal publishes whether a
    signal waits for its hook (`registry["luna.signal_pending"]`); the
    core checks it with every signal blocked and waits with `ppoll` and
    the program's mask, so the signal interrupts the wait or the wait
    does not start.
16. `net.tcp.from_fd(fd)` and `net.unix.from_fd(fd)` take over a
    listening socket the process inherited (@std.http's workers,
    systemd's LISTEN_FDS): it must be a listening stream socket of that
    family (else `"invalid"`), becomes non-blocking and close-on-exec,
    and a Unix one's file is left to the process that bound it.

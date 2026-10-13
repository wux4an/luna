# Spec: performance for the V1 pre-release (`@std.async`, `@std.net`, `@std.http`)

Status: **draft** (2026-10-13), for the V1 pre-release; the working
`@std.http` (docs/specs/std-http.md) stays as it is until then. Needs the
user's approval of decision 3 (Lua 5.1.5 patched with C stacks per
coroutine) before any work starts.

## Objective

`@std.http` serves more requests per CPU than Go's `net/http`, with the
handlers and middlewares still written in Lua 5.1, in every mode luna
has (`luna run`, built binaries, workers), without giving up a guarantee
of std-http.md (limits, timeouts, the error convention, the review
fixes). The same work makes every `@std.async` program faster: the
costs found are in the runtime, not only in HTTP.

Targets, on the benchmark of decision 1 (one CPU, 256 MB per server, wrk
with 50 keep-alive connections, no pipelining):

| Case | Today | Target |
|---|---|---|
| hello world, `app:get` + `c:text` | ~8,000 req/s | ≥ 1.2 × Go (≥ 40,000 on the development machine) |
| JSON route with logger + recover + a param | not measured | ≥ Go |
| `@std.net` echo of the same bytes (raw.lua) | ~17,000 | ≥ 100,000 |
| p99 latency at 80 % of Go's rate | not measured | ≤ Go's |
| memory per idle keep-alive connection | not measured | ≤ Go's (~8 KB) |
| 4 CPUs (workers = 4) against GOMAXPROCS = 4 | not measured | ≥ 1.2 × Go |

## Where the time goes today (measured 2026-10-13)

The development machine: 4 CPUs, Linux 6.12. Each server in a Docker
container pinned to one CPU with 256 MB; wrk on two other CPUs
(tests/std/http_data/bench/bench.sh).

| Server | req/s | µs per request |
|---|---|---|
| Go 1.24 `net/http` | ~33,000 | ~30 |
| `@std.net` + `@std.async` alone, no HTTP (raw.lua) | ~17,000 | ~59 |
| `@std.http` | ~8,000 | ~125 |

`perf record` of `@std.http` under the same load (the bootstrap's gen 3
binary, which keeps its symbols), self time by category:

| Category | Share | µs per request |
|---|---|---|
| Lua VM (luaV_execute, tables, calls, strings) | 48.7 % | ~65 |
| kernel (TCP over loopback, epoll, syscalls) | 25.6 % | ~34 |
| musl's malloc/free (mallocng) | 14.2 % | ~19 |
| Lua GC | 5.6 % | ~7 |
| libc (printf, strlen, memcpy) | 2.9 % | ~4 |
| llhttp (the parser) | 0.7 % | ~1 |

Microbenchmarks in luna's runtime (`luna run`, the same machine, noisy):

| Operation | luna | Stock Lua (reference) |
|---|---|---|
| empty Lua call | 36–55 ns | ~30 ns |
| `{}` | 119–222 ns | ~80 ns (glibc) |
| 4-field hash table | 775–1,440 ns | ~290 ns (glibc) |
| `pcall` in the main thread | 233 ns | ~100 ns |
| `pcall` inside a coroutine (a task) | **3,213 ns** | ~100 ns |
| `coroutine.create` | 2,495 ns | ~350 ns |
| resume/yield pair | 2,063 ns | ~200 ns |

A hello-world request makes 4 protected calls inside its task (counted
by wrapping `pcall`/`xpcall`), plus at least one wait (a resume/yield
pair through the scheduler) per read.

What follows from the numbers:

1. **The parser does not matter** (0.7 %): llhttp stays.
2. **Lua 5.1's missing yield-across-pcall costs ~3 µs per protected
   call**: the runtime emulates it with a Lua `pcall` that packs its
   arguments and results in tables and resumes a pooled coroutine
   (std-async.md, "Yields pass through pcall"). Four per request is
   ~13 µs before any HTTP work.
3. **Allocation is 2–3× dearer than on glibc** and is 14 % of the time
   by itself, more inside the VM's table functions.
4. **The I/O path alone is half of Go**: an `epoll_ctl` per wait (level
   triggered, a descriptor registered each time a task waits on it), an
   extra `recv` that returns EAGAIN on 31 % of reads, and a scheduler in
   Lua between every read and the next.
5. **HTTP in Lua is the other half**: a context table per request,
   header tables, the router in Lua, the response built with string
   concatenation, `string.format` for the head.

Go spends its ~30 µs mostly in the kernel and its scheduler; it has no
interpreter. To beat it, luna's per-request user-space work has to fall
from ~90 µs to under ~10 µs, which only C on the hot path can do, and
the Lua that remains (the handler) must not pay for emulation layers.

## The architecture

```
         ┌──────────── one OS thread per worker (process) ────────────┐
         │                                                            │
 kernel ─┤ epoll (edge triggered, each fd registered once)            │
         │   │                                                        │
         │   ▼                                                        │
         │ C event loop: ready queue, timer heap, fd → waiting fiber  │
         │   │                                                        │
         │   ▼                                                        │
         │ native HTTP/1 connection (C): read buffer, llhttp, router  │
         │ (radix tree in C), lazy context, response buffer, writev   │
         │   │  only the matched route's middlewares and handler      │
         │   ▼                                                        │
         │ Lua fiber (a coroutine with its own C stack): handler,     │
         │ middlewares; native pcall; waits yield straight to the loop│
         └────────────────────────────────────────────────────────────┘
```

Five layers, each measurable alone, each a phase of the plan:

1. **An allocator for Lua states** (decision 2).
2. **Fibers: coroutines with their own C stacks** (decision 3): native
   `pcall`, and yields that cross C calls, metamethods and iterators.
3. **The event loop in C** (decisions 4–6).
4. **The native HTTP/1 connection** (decisions 7–13).
5. **Several cores** (decision 14), then HTTP/2 on the same context
   (decision 15).

## Decisions

### Measuring

1. **The benchmark is bench.sh in containers**, as the user asked:
   - Each server runs pinned to one CPU with 256 MB.
   - The load is wrk with 50 connections, on other CPUs.
   - Rounds alternate between luna and Go, so outside noise reaches
     both.
   - Each phase adds its cases to bench.sh:
     - the JSON route with middlewares;
     - latency percentiles (wrk `--latency`);
     - 4 CPUs;
     - h2load for HTTP/2.
   - Each phase reports a `perf` profile of the gen 3 binary, which
     keeps its symbols (`./luna` is stripped).
   - Loopback flatters epoll and io_uring alike (both reports agree); a
     two-machine run is done before the pre-release.

   Pipelined numbers are reported only next to the plain ones: real
   clients rarely pipeline.

### The runtime

2. **Lua states get an allocator of their own** (`lua_newstate` with a
   size-class allocator in place of `luaL_newstate`'s `realloc`):
   - Lua tells the allocator the old size of every block, so free lists
     per size class (16-byte steps up to 512 bytes, from 64 KB slabs)
     need no headers.
   - Each state is used by one thread (an `async.thread` has its own
     state), so the allocator takes no lock.
   - Bigger blocks go to malloc.
   - Expected: most of the 14 % of mallocng and part of the VM's table
     cost.
   - Considered:
     - mimalloc for the whole binary (another pinned dependency; keep it
       as a follow-up if C-side allocation shows up after phase 4);
     - tuning mallocng (not configurable).

3. **Fibers: every coroutine runs on a C stack of its own** (Lua 5.1.5
   patched).
   - **How:**
     - `lua_resume` switches to the coroutine's stack;
     - `lua_yield` from any depth switches back;
     - a C function, a metamethod, a `for` iterator or a `pcall` between
       them no longer matters.
     - This is what Coco did for Lua 5.1 (LuaJIT 1.x's patch), and what
       Go does for goroutines.
   - **Stacks:**
     - `mmap`'d with a guard page and committed lazily: 64 KB reserved,
       a few KB touched;
     - pooled, like today's protected-call coroutines.
   - **The switch:** a few instructions of assembly per architecture
     (x86_64, aarch64, riscv64). musl has no `makecontext`.
   - **What it removes:**
     - the Lua `pcall`/`xpcall`/`coroutine.resume` wrappers of the
       runtime: they become the native ones everywhere;
     - std-async.md's decisions 10, 14 and 17: waits work in `for`
       iterators and metamethods, and `xpcall`'s handler runs at the
       error point.
   - **Expected:**
     - ~3 µs per protected call;
     - a resume/yield near stock Lua's 0.2 µs instead of 2 µs;
     - simpler `@std.async`.
   - **How the patch is kept:**
     - a patch file, applied when deps.lock fetches Lua; Lua is still
       never committed;
     - a new `patch` key in scripts/deps.lock;
     - covered by the Lua test suite of the project and by a stress test
       of yields from every kind of C boundary.

   This is the one decision that changes something AGENTS.md calls
   fixed ("deps/ … do not modify"). It needs the user's approval.

   Considered:
   - **Lua 5.4** (yieldable pcall through continuations, a faster VM, a
     generational GC): it changes the language luna runs. Rejected for
     V1.
   - **LuaJIT:** no riscv64, and luna's toolchain reads Lua 5.1.5's
     internals. Rejected.
   - **Keeping the wrappers and only calling `pcall` less often:** the
     user's handlers and middlewares use `pcall` freely. Rejected.

4. **The event loop moves to C**:
   - the ready queue, the timer heap (today in async.lua) and the map
     from descriptor to waiting fiber;
   - the scheduler in Lua becomes the API over it (tasks, groups,
     scopes, channels and `select` keep their semantics and tests);
   - a wait resumes its fiber from C without passing through Lua code.

5. **epoll is edge triggered, each descriptor registered once**:
   - registered when it is made or accepted, with
     `EPOLLIN|EPOLLOUT|EPOLLRDHUP|EPOLLET`, as Go's netpoller does;
   - `epoll_wait` takes up to 256 events per call;
   - a read that returns less than the buffer stops there (no EAGAIN
     read);
   - a socket being written waits for EPOLLOUT only when `send` is
     short.
   - Expected: about 2 syscalls per request (read and write) plus an
     amortized `epoll_wait`, against 3.4 today.
   - Edge triggering means every waiter must drain or remember
     readiness: the loop keeps a "ready" flag per descriptor and
     direction.

6. **io_uring is not the default**:
   - Docker's default seccomp profile blocks it;
   - Google disabled it in ChromeOS, Android apps and its servers;
   - `kernel.io_uring_disabled` exists since 6.6;
   - reported gains for small messages are 5–25 %, and nothing on
     loopback (uWebSockets #1603).
   - The loop's backend is an interface (wait, add, modify, close)
     shaped so an io_uring backend can come later:
     - multishot accept and recv with a provided buffer ring;
     - `SINGLE_ISSUER` + `DEFER_TASKRUN`;
     - chosen at startup by a probe, with epoll always the fallback.

### HTTP/1

7. **The connection is C**, from accept to the response.
   - **Owned by the C side:**
     - the read buffer: 16 KB pooled, grown only for big heads up to
       `limits.header_bytes`;
     - llhttp (strict, as today);
     - the keep-alive loop;
     - the limits and timeouts of std-http.md;
     - the deadline sweep, now in C, over the same per-connection
       deadlines.
   - **Lua sees** only the route's middlewares and handler.
   - **Kept in Lua, reached through the context's reader** (the
     interface today's h2 stream reader already has):
     - what is rare or long: Expect, upgrades (WebSocket), multipart,
       streams, SSE, files with ranges;
     - so their code and review fixes stay.

8. **The router is a radix tree in C**:
   - built at `listen` from the app's routes (static segments, params,
     wildcards, constraints: the order and rules of std-http.md);
   - parameters are offsets into the path, made strings only when read.
   - A route or app with no middlewares calls the handler directly.

9. **The context is a full userdata, one per connection, reused**:
   - **Methods:** a metatable whose `__index` is a C function that
     switches on interned key pointers.
   - **Per request:**
     - fields are reset;
     - `c.locals` and the response's headers object are made only when
       touched.
   - **Requests:**
     - method and common header names are pre-interned strings anchored
       in the registry;
     - headers stay offsets into the read buffer until `c:header(name)`
       asks;
     - `c.request.headers` (the whole table) is built once on first use.
   - **The API of std-http.md does not change.**
   - **New rule:** a context does not outlive its request. Kept after
     the handler returns, or held by a fiber after the response, it
     raises "the request is over".
     - Today a context is a plain table that silently keeps working.
     - A handler that hands data to another task copies what it needs
       (the `c:body()` string, `c.locals` values).

10. **The response is built in C**:
    - `c:text`, `c:json` (with the json core's encoder), `c:send`,
      `c:status` and `c:set_header` append to the connection's output
      buffer;
    - status lines and the usual headers are preformatted;
    - Date is formatted once per second by the loop.
    - A body that is a Lua string larger than 16 KB goes by `writev`
      without a copy, its string anchored until the write ends.
    - Files go by `sendfile`.

11. **Corking**: every complete request in the read buffer is handled
    before the loop flushes the connection's output once per turn. This
    is pipelining's whole speed-up, and also helps two responses ready
    in one turn.

12. **The handler runs on the connection's fiber**:
    - from a pool;
    - one fiber per connection, never one per request: keep-alive
      requests reuse it.
    - It is entered with a native `lua_pcall` from C. Thanks to decision
      3, a wait inside the handler yields straight to the loop, through
      every `pcall` of the middlewares.

13. **GC**:
    - Per request: no garbage beyond what the handler makes, since the
      context, the router's matches and the response buffers are reused.
    - The collector's pause and step multiplier are tuned by measurement
      (`setpause` 200–400). There is no generational mode in 5.1.
    - A step of the collector runs when the loop is idle, so pauses
      happen between requests rather than inside them.

### Beyond one core and HTTP/1

14. **Workers listen with SO_REUSEPORT**, one listener per worker. Today
    the supervisor passes one shared socket, and workers compete in
    `accept`. The kernel balances new connections.
    - Imbalance from long keep-alive connections is measured. If it
      shows, a reuseport BPF program by CPU is the remedy, not the
      default.
    - The 4-CPU case of bench.sh compares against `GOMAXPROCS=4`.

15. **HTTP/2 uses the same context and fibers**: nghttp2 is already C,
    and each stream becomes a fiber with a context over its own header
    block. h2load joins bench.sh.

### Guarantees kept

16. Every test of tests/std/http_*_test.lua passes unchanged (except
    decision 9's new error for an escaped context), as do the binaries
    and cross under qemu, and the two security reviews' regression
    tests. The C paths get a review of their own before the
    pre-release, with the h2spec, Autobahn and curl interop of the
    final checkpoint.

17. A regression gate in the test suite: tests/std/http_bench_test.lua
    (skipped under qemu) asserts ratios that do not depend on the
    machine:
    - `@std.http` at least 0.5 × raw.lua;
    - raw.lua at least 3 × today's number on the same run.

    The absolute comparison with Go stays in bench.sh, since it needs
    Docker and Go.

## Plan (phases; each is measured with bench.sh and perf before the next)

| Phase | Work | Expected after it (one CPU) |
|---|---|---|
| 1 | Allocator for Lua states (decision 2) | http ~9–10k |
| 2 | Fibers with C stacks; wrappers removed (decision 3) | http ~13–15k |
| 3 | Event loop in C, epoll ET (decisions 4–6) | raw ≥ 60k, http ~18–20k |
| 4 | Native HTTP/1 connection, router, context, response (7–13) | http ≥ 40k |
| 5 | SO_REUSEPORT workers, 4-CPU benchmark (14) | ≥ 1.2 × Go on 4 CPUs |
| 6 | HTTP/2 on the same context (15) | h2load ≥ Go's h2 |
| 7 | Review, interop, two-machine benchmark, docs | pre-release |

The expected column is an estimate, made from the profile:
- Phase 1 removes most of the allocator's share.
- Phase 2 removes the four protected calls and the slow switch.
- Phase 3 removes the Lua scheduler and a third of the syscalls.
- Phase 4 removes the HTTP work in Lua.

Each phase records its real numbers here as a decision.

## Lua 5.1, 5.4 and 5.5 measured (2026-10-13)

Stock Lua 5.1.5, 5.4.7 and 5.5.1, each compiled with `luna cc -O2`
(musl, so the allocator is the same as luna's), and luna's runtime,
running the same script. The script is the best of three runs, with
`os.clock`; times are in ns. The last row is request-shaped Lua work:
parse a request line and 6 headers, route, build a context and the
response head.

| Operation | 5.1.5 | 5.4.7 | 5.5.1 | luna (5.1.5 + runtime) |
|---|---|---|---|---|
| empty call | 29 | 21 | 15 | 27 |
| `{}` | 141 | 63 | 60 | 108 |
| 4-field hash table | 655 | 659 | 317 | 789 |
| `"a"..i.."b"` | 614 | 336 | 357 | 716 |
| `string.format` | 618 | 477 | 551 | 677 |
| method call via `__index` table | 59 | 40 | 36 | 57 |
| `pcall`, main thread | 86 | 75 | 62 | 252 |
| `coroutine.create` | 2,834 | 1,570 | 2,256 | 2,562 |
| resume/yield pair | 108 | 117 | 121 | **1,538** |
| `pcall` inside a coroutine | 79 (cannot yield) | 52 | 54 | **2,867** |
| yield *through* `pcall` | impossible | 170 | 161 | (emulated: the row above) |
| request-shaped work | 11,048 | 9,124 | 9,572 | 10,131 |

Readings:
- **The VM:** 5.4 and 5.5 are 15–45 % faster on most operations. 5.5
  also halves the cost of building hash tables.
- **The protected call:** 5.4 and 5.5 yield through `pcall` natively at
  ~0.17 µs. luna's emulation costs ~2.9 µs per call, and its resume/yield
  ~1.5 µs.
- **Coroutine creation** is slow on all of them: musl's allocator is
  behind it, so decision 2 is needed on any version.
- **What a version change does not touch:** request-shaped work in Lua
  is still ~9 µs on 5.4. Only the C hot path (phases 3–5) brings the
  request below Go's ~30 µs.

## Open questions (for the user)

- **Lua 5.4 instead of patching 5.1 (decision 3):**
  - **What 5.4 already does natively:**
    - it yields through `pcall`, metamethods and `for` iterators;
    - it has 64-bit integers, `<close>` variables, a generational GC,
      and a VM 15–45 % faster.
  - **What it costs:**
    - the language luna runs changes (integer and float subtypes,
      `_ENV` in place of `setfenv`, `table.unpack`…);
    - compiler.c's bytecode reader is rewritten for 5.4's opcodes;
    - the C API of every native module is ported;
    - every test is reviewed.

  If the answer is yes, decision 3 becomes "Lua 5.4" and the patch is
  not needed.
- **Decision 3, if Lua stays at 5.1:** may Lua 5.1.5 be patched (a patch file applied at
  fetch, never committed sources) to give coroutines their own C
  stacks? It is the change with the biggest effect on everything async.
- **Decision 9:** is it acceptable that a context used after its
  request raises, instead of working by accident?
- The target uses Go's numbers from this machine. Should the
  pre-release also publish a TechEmpower-style JSON and plaintext run?

## Sources

- Measurements: tests/std/http_data/bench/ (bench.sh, raw.lua,
  server.lua, go/main.go); perf of build/bootstrap/gen3/luna.
- Go's netpoller (edge triggered, 128 events per wait):
  https://go.dev/src/runtime/netpoll_epoll.go
- io_uring against epoll for small messages, and its caveats:
  https://github.com/uNetworking/uWebSockets/issues/1603,
  https://lkml.iu.edu/hypermail/linux/kernel/2206.3/09192.html
- io_uring restricted: https://docs.docker.com/engine/security/seccomp/,
  https://github.com/moby/moby/issues/47532,
  https://www.phoronix.com/news/Google-Restricting-IO_uring,
  https://www.phoronix.com/news/Linux-6.6-sysctl-IO_uring
- libuv's path to io_uring with epoll kept as base:
  https://github.com/libuv/libuv/issues/1947
- OpenResty's per-worker numbers and lazy request API:
  https://openresty.org/en/benchmark.html,
  https://github.com/openresty/lua-nginx-module
- PUC Lua vs LuaJIT server comparison:
  https://github.com/berwynhoyt/lua-server-benchmark
- What TechEmpower's plaintext measures (pipelining, encode/decode):
  https://docs.gofiber.io/extra/benchmarks,
  https://mail.openjdk.org/pipermail/loom-dev/2023-November/006274.html
- Prior art for C stacks per Lua 5.1 coroutine: Coco (LuaJIT 1.x),
  https://coco.luajit.org/ (archived)

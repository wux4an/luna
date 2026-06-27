<div align="center">
  <img src="assets/logo.png" alt="Luna" width="200" />
  <h1>Luna</h1>
  <strong>Write Lua. Ship a binary.</strong>
  <br>
  <img src="https://img.shields.io/badge/Lua-5.1-blue?logo=lua" alt="Lua 5.1">
  <img src="https://img.shields.io/badge/status-pre--alpha-orange" alt="pre-alpha">
  <br>
  <a href='https://ko-fi.com/R5R81YESSI' target='_blank'><img height='36' style='border:0px;height:36px;' src='https://storage.ko-fi.com/cdn/kofi6.png?v=6' border='0' alt='Buy Me a Coffee at ko-fi.com' /></a>
</div>

---

Lua is one of the fastest scripting languages ever written. It has been embedded in games, routers, databases, and operating systems for thirty years. But shipping a Lua program still means shipping a VM, asking users to install an interpreter, or wrapping everything in a fragile shell script.

**Luna ends that.**

Luna is a modern Lua 5.1 runtime. `luna run` executes your script instantly. `luna build` compiles it into a standalone static binary — no VM, no shared libraries, no runtime to install. Same code, same behavior, one file you can `scp` anywhere and it just works.

---

## 🌙 What Luna wants to be

**🚀 Run anywhere, build anywhere.**
A single `luna` binary contains everything: the interpreter, the compiler, the standard library, and the cross-compilation toolchain. No system packages. No version managers. No `sudo`.

**📦 Batteries included.**
JSON, SQLite, crypto, HTTP, WebSockets, file system, and more — all compiled into your binary, not pulled from a registry at runtime. `require("@std.sqlite")` just works, on every target, always.

**🎯 Cross-compile from one machine.**
Write on Linux, ship to Windows, macOS, FreeBSD, ARM64, RISC-V, and WASM. No Docker. No CI matrix. One command.

**🔬 Tooling that doesn't fight you.**
`luna test` discovers and runs your tests. `luna doc` generates documentation from annotations. `luna fmt` formats your code. All built in, all consistent, all zero-config.

**⚡ Fast by default, small by design.**
`luna run` starts in milliseconds. `luna build` produces small static binaries. No Electron. No JVM. No excuses.

---

## 🗺️ Status

Luna is pre-alpha. The vision is decided. The code is being written.

If you use Lua and you're tired of the packaging story, watch this repo.

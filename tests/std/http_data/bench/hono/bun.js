// The benchmark's Hono on Bun (bench.sh): the same hello world as server.lua.
import { Hono } from "hono";
const app = new Hono();
app.get("/", (c) => c.text("hello, luna"));
export default { port: 18083, hostname: "127.0.0.1", fetch: app.fetch };

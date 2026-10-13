// The benchmark's Hono on Node (bench.sh): the same hello world as server.lua.
import { serve } from "@hono/node-server";
import { Hono } from "hono";
const app = new Hono();
app.get("/", (c) => c.text("hello, luna"));
serve({ fetch: app.fetch, port: 18084, hostname: "127.0.0.1" });

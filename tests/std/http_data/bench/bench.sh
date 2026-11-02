#!/bin/sh
# Requests per second of @std.http's server against Go's net/http and
# Hono (on Bun and on Node), with raw.lua (@std.net with no HTTP work:
# the I/O path's ceiling). Each server runs in a container limited to one
# CPU and 256 MB and answers the same hello world; wrk loads it from
# other CPUs, the servers taking turns each round (a manual check,
# internals/specs/std-http.md and internals/specs/v1-performance.md). From the
# repository root:
#   sh tests/std/http_data/bench/bench.sh [rounds=3] [seconds=10] [connections=50]
# SERVERS picks some ("luna raw go hono-bun hono-node", all by default).
# Needs docker; luna's server is the repository's ./luna (static).
set -eu
ROUNDS=${1:-3} SECONDS_=${2:-10} CONNS=${3:-50}
SERVER_CPU=${SERVER_CPU:-1} LOAD_CPUS=${LOAD_CPUS:-2,3}
SERVERS=${SERVERS:-"luna raw go hono-bun hono-node"}
ALPINE=alpine:3.24 GO=golang:1.24-alpine BUN=oven/bun:1.2-alpine NODE=node:22-alpine
B=tests/std/http_data/bench
cleanup() {
    for s in luna raw go hono-bun hono-node load; do docker rm -f "bench-$s" >/dev/null 2>&1 || true; done
}
trap cleanup EXIT
cleanup
limits="--cpuset-cpus=$SERVER_CPU --cpus=1 --memory=256m --network host"
port_of() {
    case $1 in luna) echo 18080 ;; go) echo 18081 ;; raw) echo 18082 ;; hono-bun) echo 18083 ;; hono-node) echo 18084 ;; esac
}
start() {
    case $1 in
    luna) docker run -d --name bench-luna $limits -v "$PWD:/repo:ro" -w /repo $ALPINE ./luna run $B/server.lua ;;
    raw) docker run -d --name bench-raw $limits -v "$PWD:/repo:ro" -w /repo $ALPINE ./luna run $B/raw.lua ;;
    go)
        # built without limits, then run with them (a static binary)
        gobin=$(mktemp -d)
        docker run --rm -v "$PWD/$B/go:/src:ro" -v "$gobin:/out" -e CGO_ENABLED=0 $GO \
            sh -c 'mkdir -p /work && cd /work && cp /src/main.go . && go mod init bench >/dev/null 2>&1 && go build -o /out/hello .'
        docker run -d --name bench-go $limits -v "$gobin:/bin-go:ro" $ALPINE /bin-go/hello ;;
    hono-bun | hono-node)
        # Hono's packages installed once, without limits (package.json pins them)
        if [ -z "${honodir:-}" ]; then
            honodir=$(mktemp -d)
            cp $B/hono/package.json $B/hono/bun.js $B/hono/node.js "$honodir/"
            docker run --rm -v "$honodir:/app" -w /app $NODE npm install --no-audit --no-fund --silent >/dev/null
        fi
        if [ "$1" = hono-bun ]; then
            docker run -d --name bench-hono-bun $limits -v "$honodir:/app:ro" -w /app $BUN bun run bun.js
        else
            docker run -d --name bench-hono-node $limits -v "$honodir:/app:ro" -w /app $NODE node node.js
        fi ;;
    esac >/dev/null
}
for s in $SERVERS; do start "$s"; done
docker run -d --name bench-load --network host --cpuset-cpus="$LOAD_CPUS" $ALPINE sleep 3600 >/dev/null
docker exec bench-load apk add --no-cache wrk >/dev/null
for s in $SERVERS; do
    for _ in $(seq 600); do
        docker exec bench-load wget -q -O /dev/null "http://127.0.0.1:$(port_of "$s")/" 2>/dev/null && break
        sleep 0.5
    done
done
load() {  # load <port>: requests per second
    docker exec bench-load wrk -t2 -c"$CONNS" -d"${SECONDS_}s" "http://127.0.0.1:$1/" |
        awk '/Requests\/sec/ {print int($2)}'
}
for s in $SERVERS; do load "$(port_of "$s")" >/dev/null; done   # warm-up (JITs included)
for r in $(seq "$ROUNDS"); do
    line="round $r:"
    for s in $SERVERS; do line="$line $s $(load "$(port_of "$s")")"; done
    echo "$line req/s"
done
for s in $SERVERS; do docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' "bench-$s"; done

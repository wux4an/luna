#!/bin/sh
# Requests per second of @std.http's server against Go's net/http (and
# raw.lua, @std.net with no HTTP work: the I/O path's ceiling), each
# in a container limited to one CPU and 256 MB, loaded by wrk on other
# CPUs (a manual check, docs/specs/std-http.md). From the repository root:
#   sh tests/std/http_data/bench/bench.sh [rounds=3] [seconds=10] [connections=50]
# Needs docker; luna's server is the repository's ./luna (static).
set -eu
ROUNDS=${1:-3} SECONDS_=${2:-10} CONNS=${3:-50}
SERVER_CPU=${SERVER_CPU:-1} LOAD_CPUS=${LOAD_CPUS:-2,3}
ALPINE=alpine:3.24 GO=golang:1.24-alpine
cleanup() { docker rm -f bench-luna bench-raw bench-go bench-load >/dev/null 2>&1 || true; }
trap cleanup EXIT
cleanup
limits="--cpuset-cpus=$SERVER_CPU --cpus=1 --memory=256m --network host"
docker run -d --name bench-luna $limits -v "$PWD:/repo:ro" -w /repo $ALPINE \
    ./luna run tests/std/http_data/bench/server.lua >/dev/null
docker run -d --name bench-raw $limits -v "$PWD:/repo:ro" -w /repo $ALPINE \
    ./luna run tests/std/http_data/bench/raw.lua >/dev/null
# Go's server is built without limits, then run with them (a static binary).
GOBIN=$(mktemp -d)
docker run --rm -v "$PWD/tests/std/http_data/bench/go:/src:ro" -v "$GOBIN:/out" -e CGO_ENABLED=0 $GO \
    sh -c 'mkdir -p /work && cd /work && cp /src/main.go . && go mod init bench >/dev/null 2>&1 && go build -o /out/hello .'
docker run -d --name bench-go $limits -v "$GOBIN:/bin-go:ro" $ALPINE /bin-go/hello >/dev/null
docker run -d --name bench-load --network host --cpuset-cpus="$LOAD_CPUS" $ALPINE sleep 3600 >/dev/null
docker exec bench-load apk add --no-cache wrk >/dev/null
# wait for both
for port in 18080 18081 18082; do
    for _ in $(seq 600); do
        docker exec bench-load wget -q -O /dev/null "http://127.0.0.1:$port/" 2>/dev/null && break
        sleep 0.5
    done
done
load() {  # load <port>: requests per second
    docker exec bench-load wrk -t2 -c"$CONNS" -d"${SECONDS_}s" "http://127.0.0.1:$1/" |
        awk '/Requests\/sec/ {print int($2)}'
}
load 18080 >/dev/null; load 18081 >/dev/null; load 18082 >/dev/null   # warm-up
for r in $(seq "$ROUNDS"); do
    printf 'round %d: @std.http %s req/s, @std.net alone %s req/s, go %s req/s\n' "$r" "$(load 18080)" \
        "$(load 18082)" "$(load 18081)"
done
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' bench-luna bench-raw bench-go

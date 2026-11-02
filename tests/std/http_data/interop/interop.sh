#!/bin/sh
# Real clients against @std.http's server (a manual check of the final
# checkpoint, internals/specs/std-http.md): curl over HTTP/1.1, h2 (TLS, ALPN)
# and h2c (prior knowledge), and h2spec, HTTP/2's conformance suite. From
# the repository root:
#   docker run --rm -v "$PWD:/repo:ro" alpine:3.24 sh /repo/tests/std/http_data/interop/interop.sh
# luna is static, so the repository's ./luna runs in the container as is.
set -u
apk add --no-cache curl gcompat >/dev/null   # (h2spec's release binary links glibc)
cd /repo
./luna run tests/std/http_data/interop/server.lua &
server=$!
for _ in $(seq 50); do curl -s http://localhost:8080/ >/dev/null && break; sleep 0.1; done
fails=0
check() {  # check <name> <expected> <command…>
    name=$1 expected=$2; shift 2
    got=$("$@" 2>&1)
    if [ "$got" = "$expected" ]; then echo "ok: $name"; else echo "FAIL: $name: $got"; fails=$((fails + 1)); fi
}
CA=tests/std/tls_data/ca.pem
check "HTTP/1.1" "hello, interop 1.1" curl -s --http1.1 -w ' %{http_version}' http://localhost:8080/
check "h2c" "hello, interop 2" curl -s --http2-prior-knowledge -w ' %{http_version}' http://localhost:8080/
check "h2 over TLS" "hello, interop 2" curl -s --cacert $CA -w ' %{http_version}' https://localhost:8443/
check "HTTP/1.1 over TLS" "hello, interop 1.1" curl -s --http1.1 --cacert $CA -w ' %{http_version}' https://localhost:8443/
check "h2 POST" "posted" curl -s --cacert $CA --data-binary posted https://localhost:8443/echo
check "h2 1 MiB body" "1048576" sh -c "curl -s --cacert $CA https://localhost:8443/big | wc -c | tr -d ' '"
check "h2 parallel" "20" sh -c "curl -s --cacert $CA --parallel --parallel-max 20 $(for i in $(seq 20); do printf 'https://localhost:8443/?%s ' $i; done) | grep -o interop | wc -l | tr -d ' '"
check "gzip" "hello, interop" sh -c "curl -s --compressed http://localhost:8080/"
# h2spec: the HTTP/2 conformance suite (its release binary)
arch=$(uname -m); [ "$arch" = x86_64 ] && arch=amd64 || arch=arm64
if wget -q -O /tmp/h2spec.tgz "https://github.com/summerwind/h2spec/releases/download/v2.6.0/h2spec_linux_$arch.tar.gz"; then
    tar -xzf /tmp/h2spec.tgz -C /tmp
    /tmp/h2spec -h localhost -p 8443 -t -k -o 5 > /tmp/h2spec.txt 2>&1
    tail -3 /tmp/h2spec.txt; cp /tmp/h2spec.txt /out/ 2>/dev/null
    grep -q " 0 failed" /tmp/h2spec.txt || { grep -B2 -A6 "×" /tmp/h2spec.txt | head -80; fails=$((fails + 1)); }
else
    echo "skip: h2spec (no download)"
fi
kill $server
echo "$fails failed"
[ "$fails" -eq 0 ]

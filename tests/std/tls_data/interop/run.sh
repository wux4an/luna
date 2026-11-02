#!/bin/sh
# OpenSSL against @std.tls, both ways, on loopback (a manual check of the
# final checkpoint, internals/specs/std-tls.md): from the repository root,
#   docker run --rm -e OUT=/out -v "$PWD:/repo:ro" \
#     -v "$(mktemp -d):/out" alpine:3.24 sh /repo/tests/std/tls_data/interop/run.sh
# luna is static, so the repository's ./luna runs in the container as is.
set -u
apk add -q openssl >/dev/null
cd /repo
D=tests/std/tls_data
L=./luna
S=$OUT
cp /repo/tests/std/tls_data/interop/client.lua /repo/tests/std/tls_data/interop/server.lua "$S/"
echo "== OpenSSL: $(openssl version)"

echo "== luna client -> openssl s_server"
for v in 1.2 1.3; do
  flag=$([ $v = 1.2 ] && echo -tls1_2 || echo -tls1_3)
  openssl s_server -rev -accept 9443 -cert $D/server.pem -key $D/server.key $flag -alpn h2 > $S/srv.out 2>&1 &
  pid=$!; sleep 1
  $L run $S/client.lua 9443 $v h2
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
done

echo "== luna client -> s_server with an RSA certificate (1.2)"
openssl s_server -rev -accept 9444 -cert $D/server_rsa.pem -key $D/server_rsa.key -tls1_2 > /dev/null 2>&1 &
pid=$!; sleep 1; $L run $S/client.lua 9444 1.2 ""; kill $pid; wait $pid 2>/dev/null

echo "== openssl s_client -> luna server"
$L run $S/server.lua 10 9445 > $S/luna_srv.out 2>&1 &
lpid=$!; sleep 1
c() { echo "-- s_client $*"; echo | openssl s_client -connect 127.0.0.1:9445 -CAfile $D/ca.pem -verify_return_error "$@" 2>&1 | grep -E "^(Protocol|Cipher|ALPN|Verify return code|Verification|New,|Reused,|hello from)|alert|error" | sort -u | head -8; }
c -tls1_3 -servername localhost -alpn http/1.1
c -tls1_2 -servername localhost
c -tls1_2 -servername a.example -verify_hostname a.example
c -tls1_1 -servername localhost
c -tls1_2 -cipher AES128-SHA256 -servername localhost
c -tls1_2 -cipher ECDHE-ECDSA-AES128-SHA -servername localhost
echo "-- s_client resumption (1.3)"
echo | openssl s_client -connect 127.0.0.1:9445 -CAfile $D/ca.pem -tls1_3 -servername localhost -sess_out $S/sess.pem >/dev/null 2>&1
echo | openssl s_client -connect 127.0.0.1:9445 -CAfile $D/ca.pem -tls1_3 -servername localhost -sess_in $S/sess.pem 2>&1 | grep -E "^(Reused|New),"
echo "-- s_client resumption (1.2)"
echo | openssl s_client -connect 127.0.0.1:9445 -CAfile $D/ca.pem -tls1_2 -servername localhost -sess_out $S/sess2.pem >/dev/null 2>&1
echo | openssl s_client -connect 127.0.0.1:9445 -CAfile $D/ca.pem -tls1_2 -servername localhost -sess_in $S/sess2.pem 2>&1 | grep -E "^(Reused|New),"
sleep 1; kill $lpid 2>/dev/null; wait $lpid 2>/dev/null
echo "-- the luna server saw:"; cat $S/luna_srv.out

echo "== mTLS: s_client with and without a client certificate"
$L run $S/server.lua 2 9446 mtls > $S/luna_mtls.out 2>&1 &
lpid=$!; sleep 1
echo | openssl s_client -connect 127.0.0.1:9446 -CAfile $D/ca.pem -servername localhost -cert $D/client.pem -key $D/client.key 2>&1 | grep -m1 "hello from" || echo "(no data)"
echo | openssl s_client -connect 127.0.0.1:9446 -CAfile $D/ca.pem -servername localhost 2>&1 | grep -m1 -E "hello from|alert" || echo "(no data)"
sleep 1; kill $lpid 2>/dev/null; wait $lpid 2>/dev/null
cat $S/luna_mtls.out

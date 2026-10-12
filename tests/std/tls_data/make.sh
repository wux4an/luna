#!/bin/sh
# Regenerates the certificates of tests/std/tls_test.lua with OpenSSL, in an
# Alpine container (luna itself never uses OpenSSL):
#   docker run --rm -v "$PWD/tests/std/tls_data:/out" alpine:3.24 sh /out/make.sh
# then chown the files back to your user. Everything is valid for 100 years
# except expired.pem and future.pem. The password of server_encrypted.key is
# "luna-test". These keys are public test data: never use them.
set -eu
apk add --no-cache openssl >/dev/null
cd /out
rm -f ./*.pem ./*.key ./*.pin ./*.srl ./*.cnf
openssl version > openssl_version.txt

DAYS=36500

# key <file>: a P-256 key.
key() { openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$1" 2>/dev/null; }

# ca <name> <subject> [<issuer>]: a CA certificate, self-signed or by <issuer>.
ca() {
    key "$1.key"
    printf 'basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n' > ext.cnf
    if [ $# -eq 2 ]; then
        openssl req -new -x509 -key "$1.key" -subj "$2" -days $DAYS -sha256 \
            -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign \
            -out "$1.pem"
    else
        openssl req -new -key "$1.key" -subj "$2" -out csr.pem
        openssl x509 -req -in csr.pem -CA "$3.pem" -CAkey "$3.key" -CAcreateserial \
            -days $DAYS -sha256 -extfile ext.cnf -out "$1.pem" 2>/dev/null
    fi
}

# leaf <name> <issuer> <eku> <san> [<x509 dates>…]: a certificate for <san>.
leaf() {
    name=$1 issuer=$2 eku=$3 san=$4
    shift 4
    [ -f "$name.key" ] || key "$name.key"
    printf 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=%s\nsubjectAltName=%s\n' \
        "$eku" "$san" > ext.cnf
    openssl req -new -key "$name.key" -subj "/CN=$name" -out csr.pem
    if [ $# -eq 0 ]; then set -- -days $DAYS; fi
    openssl x509 -req -in csr.pem -CA "$issuer.pem" -CAkey "$issuer.key" -CAcreateserial \
        "$@" -sha256 -extfile ext.cnf -out "$name.pem" 2>/dev/null
}

LOCAL="DNS:localhost,IP:127.0.0.1,IP:::1"

ca ca "/CN=Luna Test CA"
ca other_ca "/CN=Luna Other CA"
ca intermediate "/CN=Luna Test Intermediate" ca

leaf server ca serverAuth "$LOCAL"
leaf expired ca serverAuth "$LOCAL" -not_before 20000101000000Z -not_after 20010101000000Z
leaf future ca serverAuth "$LOCAL" -not_before 21200101000000Z -not_after 21300101000000Z
leaf wrong_name ca serverAuth "DNS:other.example"
leaf untrusted other_ca serverAuth "$LOCAL"
leaf a ca serverAuth "DNS:a.example"
leaf b ca serverAuth "DNS:*.b.example"
leaf client ca clientAuth "DNS:client.example"
leaf other_client other_ca clientAuth "DNS:client.example"
leaf chained intermediate serverAuth "$LOCAL"
cat chained.pem intermediate.pem > chained_full.pem

# Names only where @std.tls refuses them: the subject's CN (no SAN at
# all), and a URI entry equal to the host.
key cn_only.key
printf 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n' > ext.cnf
openssl req -new -key cn_only.key -subj "/CN=localhost" -out csr.pem
openssl x509 -req -in csr.pem -CA ca.pem -CAkey ca.key -CAcreateserial -days $DAYS -sha256 -extfile ext.cnf \
    -out cn_only.pem 2>/dev/null
leaf uri_only ca serverAuth "URI:localhost"

# A server with an RSA key (TLS 1.2's ECDHE-RSA suites).
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out server_rsa.key 2>/dev/null
leaf server_rsa ca serverAuth "$LOCAL"

# The server's key under a password.
openssl pkey -in server.key -aes-256-cbc -passout pass:luna-test -out server_encrypted.key

# Pins: "sha256/" .. base64(sha256(SubjectPublicKeyInfo)).
pin() {
    printf 'sha256/%s\n' "$(openssl x509 -in "$1.pem" -pubkey -noout | openssl pkey -pubin -outform DER \
        | openssl dgst -sha256 -binary | openssl base64 -A)" > "$1.pin"
}
pin server
pin untrusted

rm -f csr.pem ext.cnf ./*.srl ca.key intermediate.key other_ca.key

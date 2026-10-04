#!/bin/sh
# Regenerates the key fixtures of tests/std/crypto_test.lua with OpenSSL, in
# an Alpine container (luna itself never uses OpenSSL):
#   docker run --rm -v "$PWD/tests/std/crypto_data:/out" alpine:3.22 sh /out/make.sh
# then chown the files back to your user. The password of the encrypted
# keys is "luna-test". These keys are public test data: never use them.
set -eu
apk add --no-cache openssl >/dev/null
cd /out
openssl version > openssl_version.txt
printf 'luna fixture message\n' > message.txt
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out rsa_pkcs8.pem 2>/dev/null
openssl pkey -in rsa_pkcs8.pem -traditional -out rsa_pkcs1.pem
openssl pkey -in rsa_pkcs8.pem -outform DER -out rsa_pkcs8.der
openssl pkey -in rsa_pkcs8.pem -aes-256-cbc -passout pass:luna-test -out rsa_pkcs8_encrypted.pem
openssl pkey -in rsa_pkcs8.pem -pubout -out rsa_public.pem
openssl dgst -sha256 -sign rsa_pkcs8.pem -sigopt rsa_padding_mode:pss -sigopt rsa_pss_saltlen:digest -out rsa_pss.sig message.txt
openssl dgst -sha256 -sign rsa_pkcs8.pem -out rsa_pkcs1.sig message.txt
printf 'luna secret' > oaep_plain.txt
openssl pkeyutl -encrypt -pubin -inkey rsa_public.pem -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 -pkeyopt rsa_mgf1_md:sha256 -in oaep_plain.txt -out rsa_oaep.bin
rm oaep_plain.txt
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out ec_pkcs8.pem
openssl pkey -in ec_pkcs8.pem -traditional -out ec_sec1.pem
openssl pkey -in ec_pkcs8.pem -aes-256-cbc -passout pass:luna-test -out ec_pkcs8_encrypted.pem
openssl pkey -in ec_pkcs8.pem -pubout -out ec_public.pem
openssl pkey -in ec_pkcs8.pem -pubout -outform DER -out ec_public.der
openssl dgst -sha256 -sign ec_pkcs8.pem -out ec_p256.sig message.txt
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-384 -out ec_p384.pem
openssl dgst -sha384 -sign ec_p384.pem -out ec_p384.sig message.txt
openssl genpkey -algorithm ED25519 -out ed25519.pem

openssl pkey -in ed25519.pem -pubout -out ed25519_public.pem
openssl pkeyutl -sign -rawin -inkey ed25519.pem -in message.txt -out ed25519.sig

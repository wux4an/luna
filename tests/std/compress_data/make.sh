#!/bin/sh
# Regenerates the fixtures of tests/std/compress_test.lua with the real
# tools (gzip, brotli, zstd; Python's zlib for zlib and raw deflate), in an
# Alpine container (luna itself never runs them):
#   docker run --rm -v "$PWD/tests/std/compress_data:/out" alpine:3.24 sh /out/make.sh
# then chown the files back to your user.
set -eu
apk add --no-cache gzip brotli zstd python3 >/dev/null
cd /out
rm -f ./*.txt ./*.bin ./*.gz ./*.zlib ./*.deflate ./*.br ./*.zst
{ gzip --version | head -1; brotli --version; zstd --version; python3 -c 'import zlib; print("zlib", zlib.ZLIB_RUNTIME_VERSION)'; } > versions.txt

# The inputs: text (compresses well), random bytes (does not), nothing.
python3 - <<'PY'
import random
words = "luna lua compress stream gzip brotli zstd deflate window level bomb chunk".split()
r = random.Random(42)
lines = [" ".join(r.choice(words) for _ in range(r.randint(3, 15))) for _ in range(3000)]
open("text.txt", "w").write("\n".join(lines) + "\n")
open("random.bin", "wb").write(bytes(r.getrandbits(8) for _ in range(16384)))
open("empty.txt", "w").write("")
PY

# Each input in each format, by the tools.
pyz() {  # pyz <wbits> <in> <out>: zlib (15) or raw deflate (-15)
    python3 -c "import sys, zlib; c = zlib.compressobj(9, zlib.DEFLATED, int(sys.argv[1])); d = open(sys.argv[2], 'rb').read(); open(sys.argv[3], 'wb').write(c.compress(d) + c.flush())" "$@"
}
for f in text.txt random.bin empty.txt; do
    gzip -9 -n -c "$f" > "$f.gz"
    pyz 15 "$f" "$f.zlib"
    pyz -15 "$f" "$f.deflate"
    brotli -q 11 -c "$f" > "$f.br"
    zstd -q -19 -c "$f" > "$f.zst"
done

# gzip members one after another (as `cat a.gz b.gz`): one stream to gzip -d.
printf 'first member\n' | gzip -n > multi.gz
printf 'second member\n' | gzip -n >> multi.gz

# Damaged: a wrong checksum (gzip's CRC-32 and zlib's Adler-32 in their
# trailers, zstd's content checksum), a broken byte inside, cut short.
python3 - <<'PY'
def patch(src, dst, at, xor=0xFF):
    d = bytearray(open(src, "rb").read())
    d[at] ^= xor
    open(dst, "wb").write(bytes(d))
patch("text.txt.gz", "bad_crc.gz", -8)          # CRC-32
patch("text.txt.zlib", "bad_adler.zlib", -1)    # Adler-32
patch("text.txt.zst", "bad_checksum.zst", -1)   # XXH64 (low 32 bits)
for ext in ("gz", "zlib", "deflate", "br", "zst"):
    d = open("text.txt." + ext, "rb").read()
    open("truncated." + ext, "wb").write(d[: len(d) // 2])
    open("trailing." + ext, "wb").write(d + b"garbage")
    patch("text.txt." + ext, "corrupt." + ext, len(d) // 3, 0x5A)
PY

# Bombs: 128 MiB of zeros (twice the 64 MiB limit) in a few KB.
head -c 134217728 /dev/zero | gzip -9 -n > bomb.gz
head -c 134217728 /dev/zero | brotli -q 11 -c > bomb.br
head -c 134217728 /dev/zero | zstd -q -19 -c > bomb.zst

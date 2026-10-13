#!/bin/sh
# Regenerates the fixtures of tests/std/archive_test.lua with the real
# tools (GNU tar, bsdtar, Info-ZIP zip; Python's tarfile and zipfile for
# what the tools refuse to write: hostile and odd archives), in an Alpine
# container (luna itself never runs them):
#   docker run --rm -e OWNER=$(id -u):$(id -g) -v "$PWD/tests/std/archive_data:/out" alpine:3.24 sh /out/make.sh
# (OWNER gets the files back). manifest.json lists what each
# archive holds, as Python's tarfile and zipfile read it.
set -eu
apk add --no-cache tar libarchive-tools zip unzip gzip zstd python3 >/dev/null
cd /out
rm -rf ./*.tar ./*.tar.gz ./*.tar.zst ./*.tgz ./*.zip manifest.json versions.txt
{ tar --version | head -1; bsdtar --version; zip -v | sed -n 2p; python3 --version; } > versions.txt

W=$(mktemp -d)
T=$W/tree
# The tree: text, an empty file, random bytes past 64 KiB, nested
# directories, an empty one, an executable, a name past 100 bytes, a
# non-ASCII name, a symlink and a hard link; every time 1700000000.
mkdir -p "$T/dir/sub" "$T/emptydir" "$T/ñandú" "$T/long"
printf 'Hello, archive\n' > "$T/hello.txt"
: > "$T/empty.txt"
printf 'deep\n' > "$T/dir/sub/deep.txt"
printf 'caf\303\251\n' > "$T/ñandú/café.txt"
printf '#!/bin/sh\necho hi\n' > "$T/run.sh"; chmod 755 "$T/run.sh"
python3 -c "
import random
r = random.Random(7)
open('$T/data.bin', 'wb').write(bytes(r.getrandbits(8) for _ in range(70000)))
words = 'luna tar zip entry header block deflate store pax ustar'.split()
open('$T/text.txt', 'w').write('\n'.join(' '.join(r.choice(words) for _ in range(9)) for _ in range(600)) + '\n')"
LONG=long/$(printf 'n%.0s' $(seq 120)).txt
printf 'long name\n' > "$T/$LONG"
ln -s hello.txt "$T/link"
ln "$T/hello.txt" "$T/hard.txt"
find "$T" -exec touch -h -d @1700000000 {} +
chmod 644 "$T/hello.txt" "$T/empty.txt" "$T/data.bin" "$T/text.txt"
chmod 755 "$T/dir" "$T/emptydir"
# ustar and v7 cannot hold the long name (nor v7 the non-ASCII directory's
# meaning, which it keeps as bytes): a tree without it.
S=$W/short; cp -a "$T" "$S"; rm -rf "$S/long"

TARS="--sort=name --owner=0 --group=0 --numeric-owner"
(cd "$T" && tar $TARS --format=gnu -cf /out/gnu.tar .)
(cd "$T" && tar $TARS --format=pax --pax-option=delete=atime,delete=ctime -cf /out/pax.tar .)
(cd "$S" && tar $TARS --format=ustar -cf /out/ustar.tar .)
(cd "$S" && tar $TARS --format=v7 -cf /out/v7.tar .)
(cd "$T" && bsdtar -cf /out/bsd.tar --uid 0 --gid 0 .)
(cd "$T" && tar $TARS --format=gnu -czf /out/gnu.tar.gz .)
(cd "$T" && tar $TARS --format=pax --pax-option=delete=atime,delete=ctime --zstd -cf /out/pax.tar.zst .)
# Base-256 numbers (GNU): a uid past 2097151 and a time before 1970.
G=$W/b256; mkdir "$G"; printf 'old\n' > "$G/old.txt"; touch -d @-86400 "$G/old.txt"
(cd "$G" && tar --format=gnu --owner=3000000 --group=0 --numeric-owner -cf /out/gnu_base256.tar old.txt)
# Sparse files: GNU's 'S' entries and pax's GNU.sparse records (unsupported).
P=$W/sparse; mkdir "$P"; truncate -s 1048576 "$P/holes.bin"; printf 'x' | dd of="$P/holes.bin" bs=1 seek=524288 conv=notrunc 2>/dev/null
(cd "$P" && tar --format=gnu --sparse -cf /out/sparse_gnu.tar holes.bin)
(cd "$P" && tar --format=pax --sparse -cf /out/sparse_pax.tar holes.bin)

# zip: Info-ZIP with deflate, stored, symlinks kept, zip64 forced,
# streamed to a pipe (data descriptors), a self-extracting stub before
# it (offsets adjusted with -A, and not), encrypted.
(cd "$T" && zip -q -r -D /out/info.zip . -x hard.txt -x link)
(cd "$T" && zip -q -r -X -D -y /out/symlinks.zip link hello.txt)
(cd "$T" && zip -q -r -X -D -0 /out/store.zip hello.txt data.bin text.txt)
(cd "$T" && zip -q -X -fz /out/zip64.zip hello.txt text.txt)
(cd "$T" && zip -q -X - hello.txt text.txt | cat > /out/stream.zip)
(cd "$T" && zip -q -X -P secret /out/encrypted.zip hello.txt)
printf '#!/bin/sh\necho stub\nexit 0\n' > "$W/stub"
cat "$W/stub" /out/store.zip > /out/stub_raw.zip
cp /out/stub_raw.zip /out/stub.zip; zip -q -A /out/stub.zip
# A pipe given to zip with -fz: zip 3.0 writes an end record pointing at
# a zip64 record it never writes (no tool reads it: an error case).
(cd "$T" && cat text.txt | zip -q -X -fz - - | cat > /out/stdin.zip)

python3 - <<'PY'
import calendar, io, json, os, tarfile, zipfile, zlib

# Python's own zip (deflate, no extra fields), an empty one, other methods,
# a Windows-style name.
with zipfile.ZipFile("python.zip", "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr(zipfile.ZipInfo("a/b.txt", (2023, 11, 14, 22, 13, 20)), "python\n")
    z.writestr(zipfile.ZipInfo("a/", (2023, 11, 14, 22, 13, 20)), "")
zipfile.ZipFile("empty.zip", "w").close()
with zipfile.ZipFile("lzma.zip", "w", zipfile.ZIP_LZMA) as z:
    z.writestr("x.txt", "lzma\n")
with zipfile.ZipFile("bzip2.zip", "w", zipfile.ZIP_BZIP2) as z:
    z.writestr("x.txt", "bzip2\n")
with zipfile.ZipFile("backslash.zip", "w") as z:
    z.writestr("dir\\file.txt", "windows\n")

# Hostile tars (Python writes what GNU tar refuses to).
def tar(name, members, mode="w"):
    with tarfile.open(name, mode, format=tarfile.PAX_FORMAT) as t:
        for m in members:
            info = tarfile.TarInfo(m["name"])
            info.mtime = 1700000000
            info.type = m.get("type", tarfile.REGTYPE)
            info.mode = m.get("mode", 0o644)
            info.linkname = m.get("link", "")
            data = m.get("data", b"")
            if info.type == tarfile.REGTYPE:
                info.size = len(data)
                t.addfile(info, io.BytesIO(data))
            else:
                t.addfile(info)
tar("dotdot.tar", [{"name": "ok.txt", "data": b"ok\n"}, {"name": "../evil.txt", "data": b"evil\n"}])
tar("dotdot_inner.tar", [{"name": "a/../../evil.txt", "data": b"evil\n"}])
tar("absolute.tar", [{"name": "/tmp/luna-archive-evil.txt", "data": b"evil\n"}])
tar("symlink_out.tar", [{"name": "out", "type": tarfile.SYMTYPE, "link": "/tmp"},
                        {"name": "out/luna-archive-evil.txt", "data": b"evil\n"}])
tar("symlink_parent.tar", [{"name": "up", "type": tarfile.SYMTYPE, "link": ".."},
                           {"name": "up/evil.txt", "data": b"evil\n"}])
tar("symlink_chain.tar", [{"name": "a", "type": tarfile.SYMTYPE, "link": "."},
                          {"name": "a/b", "type": tarfile.SYMTYPE, "link": "../.."},
                          {"name": "a/b/evil.txt", "data": b"evil\n"}])
tar("symlink_abs.tar", [{"name": "passwd", "type": tarfile.SYMTYPE, "link": "/etc/passwd"}])
tar("symlink_in.tar", [{"name": "dir/target.txt", "data": b"inside\n"},
                       {"name": "dir/link", "type": tarfile.SYMTYPE, "link": "target.txt"},
                       {"name": "up", "type": tarfile.SYMTYPE, "link": "dir/../dir"}])
tar("hardlink_out.tar", [{"name": "pw", "type": tarfile.LNKTYPE, "link": "/etc/passwd"}])
tar("hardlink_rel.tar", [{"name": "pw", "type": tarfile.LNKTYPE, "link": "../outside.txt"}])
tar("hardlink_in.tar", [{"name": "one.txt", "data": b"one\n"},
                        {"name": "two.txt", "type": tarfile.LNKTYPE, "link": "one.txt"}])
tar("setuid.tar", [{"name": "suid", "data": b"#!/bin/sh\n", "mode": 0o6755},
                   {"name": "sticky/", "type": tarfile.DIRTYPE, "mode": 0o1777}])
tar("device.tar", [{"name": "null", "type": tarfile.CHRTYPE},
                   {"name": "disk", "type": tarfile.BLKTYPE},
                   {"name": "pipe", "type": tarfile.FIFOTYPE},
                   {"name": "after.txt", "data": b"after\n"}])
tar("file_then_dir.tar", [{"name": "x", "data": b"file\n"}, {"name": "x/y.txt", "data": b"y\n"}])
tar("duplicate.tar", [{"name": "same.txt", "data": b"first\n"}, {"name": "same.txt", "data": b"second\n"}])

# A bomb: a 2 GiB file of zeros (twice the 1 GiB default) in a few KB.
with open("bomb.tar.zst", "wb") as out:
    import subprocess
    p = subprocess.Popen(["zstd", "-q", "-19", "-c"], stdin=subprocess.PIPE, stdout=out)
    info = tarfile.TarInfo("zeros.bin"); info.size = 2 << 30; info.mtime = 1700000000
    p.stdin.write(info.tobuf(tarfile.USTAR_FORMAT))
    zero = bytes(1 << 20)
    for _ in range(2048): p.stdin.write(zero)
    p.stdin.write(bytes(1024))
    p.stdin.close(); p.wait()

# Hostile zips.
def z(name, members):
    with zipfile.ZipFile(name, "w", zipfile.ZIP_DEFLATED) as zf:
        for m in members:
            info = zipfile.ZipInfo(m["name"], (2023, 11, 14, 22, 13, 20))
            info.create_system = 3
            info.external_attr = m.get("attr", 0o100644) << 16
            zf.writestr(info, m.get("data", b""))
z("zip_dotdot.zip", [{"name": "../evil.txt", "data": b"evil\n"}])
z("zip_absolute.zip", [{"name": "/tmp/luna-archive-evil.txt", "data": b"evil\n"}])
z("zip_backslash_dotdot.zip", [{"name": "..\\evil.txt", "data": b"evil\n"}])
z("zip_symlink_out.zip", [{"name": "out", "attr": 0o120777, "data": b"/tmp"},
                          {"name": "out/luna-archive-evil.txt", "data": b"evil\n"}])
z("zip_setuid.zip", [{"name": "suid", "attr": 0o104755, "data": b"#!/bin/sh\n"}])

# A zip whose local header names another file than its directory entry
# (the central directory says "good.txt", the local header "evil.txt").
data = bytearray(open("store.zip", "rb").read())
with zipfile.ZipFile("mismatch.zip", "w") as zf:
    zf.writestr(zipfile.ZipInfo("good.txt", (2023, 11, 14, 22, 13, 20)), "x\n")
m = bytearray(open("mismatch.zip", "rb").read())
m[30:38] = b"evil.txt"
open("mismatch.zip", "wb").write(bytes(m))

# The manifest: what Python reads in each archive.
def kind_tar(i):
    if i.isreg(): return "file"
    if i.isdir(): return "dir"
    if i.issym(): return "symlink"
    if i.islnk(): return "hardlink"
    return "other"
manifest = {}
for f in sorted(os.listdir(".")):
    entries = []
    try:
        if f.endswith(".zip"):
            with zipfile.ZipFile(f) as zf:
                for i in zf.infolist():
                    attr = i.external_attr >> 16
                    kind = "dir" if i.filename.endswith("/") else ("symlink" if attr & 0o170000 == 0o120000 else "file")
                    e = {"name": i.filename, "kind": kind, "size": i.file_size if kind == "file" else 0,
                         "mtime": calendar.timegm(i.date_time + (0, 0, 0))}
                    if attr and i.create_system == 3: e["mode"] = "%o" % (attr & 0o7777)
                    if kind == "file" and not i.flag_bits & 1 and i.compress_type in (0, 8):
                        e["crc32"] = i.CRC
                    if kind == "symlink": e["link"] = zf.read(i).decode()
                    entries.append(e)
        elif ".tar" in f:
            if f.startswith("bomb") or f.startswith("sparse"): continue
            with tarfile.open(f) as t:
                for i in t:
                    name = i.name + ("/" if i.isdir() and not i.name.endswith("/") else "")
                    e = {"name": name, "kind": kind_tar(i), "size": i.size if i.isreg() else 0,
                         "mode": "%o" % (i.mode & 0o7777), "mtime": int(i.mtime)}
                    if i.issym() or i.islnk(): e["link"] = i.linkname
                    if i.isreg(): e["crc32"] = zlib.crc32(t.extractfile(i).read())
                    entries.append(e)
        else:
            continue
    except Exception as err:
        continue
    manifest[f] = entries
json.dump(manifest, open("manifest.json", "w"), indent=1, sort_keys=True, ensure_ascii=False)
PY
rm -rf "$W"
[ -z "${OWNER:-}" ] || chown -R "$OWNER" /out

#!/bin/sh
# scripts/ci/pack_tree.sh <what> <out>: packs the files a fresh checkout lacks (everything the repository ignores).
#   cache <out.tar>   all of them but the tests' cache and the bootstrap's scratch: a CI cache that makes the next
#                     build incremental (objects, gen 0, fetched sources, LuaLS, lib/)
#   luna <out.tar.zst>       ./luna and lib/: luna's tree, the release artifact
#   workspace <out.tar.zst>  the rest that tests need on another machine (build/'s tables, fetched sources, gen 0)
# A job that unpacks luna and workspace over a checkout can run any suite or the bootstrap.
set -eu
what="$1"; out="$2"
all() { git ls-files -z --others --ignored --exclude-standard; }
common='^(\.xmake|\.downloads|vendor|\.cache)/|^build/(tests|bootstrap|seed|\.objs|\.build_cache|\.deps|lld|xmake-gen0|luals/objs)/|^compile_commands\.json$'
case "$what" in
    cache)
        all | grep -zv -E '^\.cache/|^build/(tests|bootstrap|seed)/|^compile_commands\.json$' | tar --null -T - -cf "$out" ;;
    luna)
        all | grep -z -E '^(luna|lib/.*)$' | tar --null -T - -c --zstd -f "$out" ;;
    workspace)
        all | grep -zv -E "$common|^luna\$|^lib/" | tar --null -T - -c --zstd -f "$out" ;;
    *) echo "pack_tree.sh: cache, luna or workspace" >&2; exit 2 ;;
esac
ls -l "$out"

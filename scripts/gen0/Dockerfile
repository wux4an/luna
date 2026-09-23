# Generation 0 of the Luna compiler (see CONCLUSION.md).
#
# Alpine publishes static LLVM/Clang built against musl + libstdc++, which is
# exactly what the host needs. LLD only ships as a .so, so it is built
# separately (scripts/gen0/build.sh). Pinned versions: if Alpine edge
# stops serving this revision, LUNA_LLVM has to be bumped together with the
# LLD tag in build.sh.
FROM alpine:edge

ARG LUNA_LLVM=22.1.8-r1

RUN apk add --no-cache \
        build-base cmake samurai git curl xz xmake \
        zlib-static zstd-static \
        llvm22-dev=${LUNA_LLVM} llvm22-static=${LUNA_LLVM} \
        llvm22-gtest=${LUNA_LLVM} \
        clang22-dev=${LUNA_LLVM} clang22-static=${LUNA_LLVM}

ENV LUNA_LLVM_ROOT=/usr/lib/llvm22

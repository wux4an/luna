# Generation 0 of the Luna compiler (see internals/compiler.md).
#
# Alpine publishes static LLVM/Clang built against musl + libstdc++, which is
# exactly what the host needs. LLD only ships as a .so, so it is built
# separately (scripts/gen0/build.sh).
#
# Branch and versions come from scripts/alpine.lock; scripts/xmake/gen0.lua
# passes them as --build-arg.
ARG ALPINE_BRANCH
FROM alpine:${ALPINE_BRANCH}

ARG PACKAGES
RUN test -n "${PACKAGES}" && \
    apk add --no-cache build-base cmake samurai git curl xz xmake ${PACKAGES}

ENV LUNA_LLVM_ROOT=/usr/lib/llvm22

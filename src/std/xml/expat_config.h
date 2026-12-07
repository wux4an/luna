/* expat's configuration for luna (copied over the fetched tree by
 * scripts/deps.lock's overlay): what expat's configure/CMake would write.
 * The targets are Linux with musl, macOS and Windows (mingw-w64). */
#ifndef EXPAT_CONFIG_H
#define EXPAT_CONFIG_H 1

#if __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
#define BYTEORDER 4321
#define WORDS_BIGENDIAN 1
#else
#define BYTEORDER 1234
#endif

/* Hash salt entropy: getrandom(2) on Linux (musl provides it), arc4random_buf on macOS, rand_s on Windows
 * (expat's own choice when _WIN32 is defined). */
#if defined(__linux__)
#define HAVE_GETRANDOM 1
#define HAVE_SYSCALL_GETRANDOM 1
#elif defined(__APPLE__)
#define HAVE_ARC4RANDOM_BUF 1
#endif

#define HAVE_FCNTL_H 1
#define HAVE_STDINT_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_UNISTD_H 1
#define STDC_HEADERS 1

/* Internal DTDs and general entities, with expat's protection against
 * amplification (billion laughs); external entities are never loaded
 * (no handler is installed). Namespaces are available on request. */
#define XML_DTD 1
#define XML_GE 1
#define XML_NS 1
#define XML_CONTEXT_BYTES 1024

#endif

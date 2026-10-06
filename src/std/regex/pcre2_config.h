/* PCRE2's config.h for @std.regex: what its configure script writes for
 * luna's targets (Linux, musl, static), installed over the library's tree
 * by scripts/deps.lock's overlay. The values not listed are PCRE2's
 * defaults (pcre2_internal.h). PCRE2_CODE_UNIT_WIDTH, HAVE_CONFIG_H and
 * PCRE2_STATIC come from src/std/regex/build.conf. */

#define HAVE_ASSERT_H 1
#define HAVE_BUILTIN_MUL_OVERFLOW 1
#define HAVE_BUILTIN_UNREACHABLE 1
#define HAVE_INTTYPES_H 1
#define HAVE_LIMITS_H 1
#define HAVE_STDINT_H 1
#define HAVE_STDIO_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRINGS_H 1
#define HAVE_STRING_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_UNISTD_H 1
#define HAVE_WCHAR_H 1

/* The 8-bit library, UTF-8 and Unicode properties, and the JIT. */
#define SUPPORT_PCRE2_8 1
#define SUPPORT_UNICODE 1
#define SUPPORT_JIT 1

/* Linker visibility: everything is static in a luna binary. */
#define PCRE2_EXPORT

/* Limits: PCRE2's defaults. @std.regex lowers the match limit per pattern
 * with `match_limit`. */
#define LINK_SIZE 2
#define HEAP_LIMIT 20000000
#define MATCH_LIMIT 10000000
#define MATCH_LIMIT_DEPTH MATCH_LIMIT
#define MAX_NAME_COUNT 10000
#define MAX_NAME_SIZE 128
#define MAX_VARLOOKBEHIND 255
#define PARENS_NEST_LIMIT 250

/* Newline is LF; \R matches any Unicode newline. */
#define NEWLINE_DEFAULT 2

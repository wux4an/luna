/*
 *  _________________________________________
 * / luna/src/backend/xml_stub.cpp           \
 * |                                         |
 * | libxml2's functions, for LLD's COFF     |
 * | driver: manifests are never merged      |
 * |                                         |
 * | License: MPL 2.0                        |
 * |                                         |
 * \ Copyright (c) 2026 wux4an               /
 *  -----------------------------------------
 *        \   ,__,
 *         \  (oo)____
 *            (__)    )\
 *               ||--|| *
 */

// LLVM's WindowsManifest library (lld-link's /manifest merging) calls libxml2, which luna does not link:
// Alpine's LLVM is built with it, and a static libxml2 would bring its own dependencies for a feature a
// build of a Lua program never uses. These stand in for the functions it names: the parser finds no document, so
// merging a manifest is an error that lld reports, and nothing else runs.
#include <cstddef>

namespace {
void free_nothing(void *) {}
} // namespace

extern "C" {
// libxml2 declares xmlFree as a variable holding the function.
void (*xmlFree)(void *) = free_nothing;
void *xmlReadMemory(const char *, int, const char *, const char *, int) { return nullptr; }
void *xmlNewDoc(const unsigned char *) { return nullptr; }
void *xmlDocGetRootElement(void *) { return nullptr; }
void xmlDocSetRootElement(void *, void *) {}
void *xmlNewNs(void *, const unsigned char *, const unsigned char *) { return nullptr; }
void *xmlCopyNamespace(void *) { return nullptr; }
void *xmlNewProp(void *, const unsigned char *, const unsigned char *) { return nullptr; }
void *xmlAddChild(void *, void *) { return nullptr; }
void xmlUnlinkNode(void *) {}
void xmlFreeNode(void *) {}
void xmlFreeNs(void *) {}
void xmlFreeDoc(void *) {}
unsigned char *xmlStrdup(const unsigned char *) { return nullptr; }
void xmlDocDumpFormatMemoryEnc(void *, unsigned char **buffer, int *size, const char *, int) {
    *buffer = nullptr;
    *size = 0;
}
void xmlSetGenericErrorFunc(void *, void *) {}
}

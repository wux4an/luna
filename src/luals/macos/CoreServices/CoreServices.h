/* luna's stand-in for <CoreServices/CoreServices.h> (internals/specs/release-pipeline.md, phase 5b): bee.lua's
 * filewatch.h includes it for FSEvents, and luna's macOS bundle has no frameworks. Only the names filewatch.h uses are
 * declared; filewatch_stub.cpp is the implementation that goes with them (no file events on macOS yet). */
#ifndef LUNA_FAKE_CORESERVICES_H
#define LUNA_FAKE_CORESERVICES_H

#include <dispatch/dispatch.h>
#include <stdint.h>

typedef const void *CFArrayRef;
typedef void *FSEventStreamRef;
typedef uint32_t FSEventStreamEventFlags;

#endif

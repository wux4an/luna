/* bee.lua's os_version() on macOS asks the Objective-C runtime (NSProcessInfo), which luna's bundle has no libobjc for
 * (internals/specs/release-pipeline.md, phase 5b): this one reads the same number from the kernel, `kern.osproductversion`
 * ("14.5" or "14.5.1"). It takes the place of bee/version.cpp. */
#include <bee/version.h>

#include <sys/sysctl.h>

#include <cstdlib>

namespace bee {
    version os_version() noexcept {
        char text[64] = {};
        size_t size   = sizeof text - 1;
        if (sysctlbyname("kern.osproductversion", text, &size, nullptr, 0) != 0) {
            return { 0, 0, 0 };
        }
        uint32_t part[3] = { 0, 0, 0 };
        int at           = 0;
        for (const char* p = text; *p && at < 3; ++p) {
            if (*p == '.') {
                ++at;
            } else if (*p >= '0' && *p <= '9') {
                part[at] = part[at] * 10 + static_cast<uint32_t>(*p - '0');
            }
        }
        return { part[0], part[1], part[2] };
    }
}

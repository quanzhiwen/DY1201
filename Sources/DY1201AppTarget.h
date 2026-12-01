#ifndef DY1201_APP_TARGET_H
#define DY1201_APP_TARGET_H
#include <string.h>

static inline int DY1201AppTargetMatches(const char *bundleID, const char *executable) {
    if (bundleID && (!strcmp(bundleID, "com.ss.iphone.ugc.Aweme") ||
                     !strcmp(bundleID, "com.ss.iphone.ugc.aweme.lite"))) return 1;
    return executable && (!strcmp(executable, "Aweme") || !strcmp(executable, "AwemeHM"));
}
#endif

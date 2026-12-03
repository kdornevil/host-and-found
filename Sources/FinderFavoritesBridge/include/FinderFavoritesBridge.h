#ifndef FINDER_FAVORITES_BRIDGE_H
#define FINDER_FAVORITES_BRIDGE_H

#include <CoreFoundation/CoreFoundation.h>

CFArrayRef _Nullable MSCCopyFinderFavoriteURLs(CFIndex * _Nonnull unreadableCount) CF_RETURNS_RETAINED;

#endif

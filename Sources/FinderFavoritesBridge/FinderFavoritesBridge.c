#include <CoreServices/CoreServices.h>

#include "FinderFavoritesBridge.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
CFArrayRef MSCCopyFinderFavoriteURLs(CFIndex *unreadableCount) {
    *unreadableCount = 0;

    LSSharedFileListRef list = LSSharedFileListCreate(
        kCFAllocatorDefault,
        CFSTR("com.apple.LSSharedFileList.FavoriteServers"),
        NULL
    );
    if (list == NULL) {
        return NULL;
    }

    CFArrayRef snapshot = LSSharedFileListCopySnapshot(list, NULL);
    CFRelease(list);
    if (snapshot == NULL) {
        return NULL;
    }

    CFMutableArrayRef urls = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    if (urls == NULL) {
        CFRelease(snapshot);
        return NULL;
    }

    const LSSharedFileListResolutionFlags flags =
        kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes;
    const CFIndex count = CFArrayGetCount(snapshot);
    for (CFIndex index = 0; index < count; index++) {
        LSSharedFileListItemRef item = (LSSharedFileListItemRef)CFArrayGetValueAtIndex(snapshot, index);
        CFURLRef url = LSSharedFileListItemCopyResolvedURL(item, flags, NULL);
        if (url == NULL) {
            (*unreadableCount)++;
            continue;
        }

        CFStringRef original = CFURLGetString(url);
        if (original != NULL && CFStringGetLength(original) > 0) {
            CFArrayAppendValue(urls, original);
        } else {
            (*unreadableCount)++;
        }
        CFRelease(url);
    }

    CFRelease(snapshot);
    return urls;
}
#pragma clang diagnostic pop

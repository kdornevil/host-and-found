import Dispatch
import Foundation

import FinderFavoritesBridge

public struct FinderFavoritesSnapshot: Sendable {
    public let urls: [String]
    public let unreadableCount: Int

    public init(urls: [String], unreadableCount: Int) {
        self.urls = urls
        self.unreadableCount = unreadableCount
    }
}

public enum FinderFavoritesError: LocalizedError {
    case unavailable

    public var errorDescription: String? {
        "Finder favorites could not be read. You can still add a server manually."
    }
}

public enum FinderFavorites {
    public static func read() async throws -> FinderFavoritesSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var unreadableCount = 0
                guard let result = MSCCopyFinderFavoriteURLs(&unreadableCount),
                      let urls = (result as NSArray) as? [String]
                else {
                    continuation.resume(throwing: FinderFavoritesError.unavailable)
                    return
                }
                continuation.resume(returning: FinderFavoritesSnapshot(urls: urls, unreadableCount: unreadableCount))
            }
        }
    }
}

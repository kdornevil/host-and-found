#if DEBUG
import AppKit
import ServerConnectCore
import ServiceManagement

struct VerificationConfiguration: Decodable {
    let start: AppDelegate.InitialSurface?
    let minimumWindow: Bool?
    let favorites: [String]?
    let unreadableCount: Int?
    let favoritesUnavailable: Bool?
    let importDelayMilliseconds: Int?
    let resolvedHosts: [String: String]?
    let lookupDelayMilliseconds: Int?
    let rejectOpens: Bool?
    let loginItems: LoginItemsFixture?

    struct LoginItemsFixture: Decodable {
        let status: FixtureStatus?
        let register: [FixtureOutcome]?
        let unregister: [FixtureOutcome]?
    }
    enum FixtureStatus: String, Decodable {
        case enabled, notRegistered, notFound, requiresApproval
        var value: SMAppService.Status {
            switch self {
            case .enabled: .enabled
            case .notRegistered: .notRegistered
            case .notFound: .notFound
            case .requiresApproval: .requiresApproval
            }
        }
    }
    struct FixtureOutcome: Decodable {
        let status: FixtureStatus
        let error: Bool?
    }

    static func load(arguments: [String]) throws -> (Self, URL) {
        guard let index = arguments.firstIndex(of: "--verification-config"),
              arguments.indices.contains(index + 1),
              arguments[index + 1].hasPrefix("/") else {
            throw ConfigurationError.missingPath
        }

        let configURL = URL(filePath: arguments[index + 1]).resolvingSymlinksInPath()
        let directory = configURL.deletingLastPathComponent()
        let scratchRoots = [NSTemporaryDirectory(), "/tmp", "/private/tmp"].map {
            URL(filePath: $0, directoryHint: .isDirectory).resolvingSymlinksInPath().path
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        guard scratchRoots.contains(where: { directory.path.hasPrefix("/\($0)/") }) else {
            throw ConfigurationError.invalidLocation
        }
        return (try JSONDecoder().decode(Self.self, from: Data(contentsOf: configURL)), directory)
    }

    @MainActor
    func makeDelegate(in directory: URL) throws -> AppDelegate {
        let store = directory.appending(path: "servers.json")
        let receipt = directory.appending(path: "opened-urls.jsonl")
        for file in [store, receipt, directory.appending(path: "login-items.jsonl")] {
            if (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
                throw ConfigurationError.invalidLocation
            }
        }

        let dependencies = AppDependencies(
            storeURL: store,
            readFavorites: {
                if let delay = importDelayMilliseconds, delay > 0 {
                    try await Task.sleep(for: .milliseconds(delay))
                }
                if favoritesUnavailable == true {
                    throw ConfigurationError.favoritesUnavailable
                }
                if let favorites {
                    return FinderFavoritesSnapshot(urls: favorites, unreadableCount: unreadableCount ?? 0)
                }
                return try await FinderFavorites.read()
            },
            resolveHost: { host in
                if let delay = lookupDelayMilliseconds, delay > 0 {
                    try? await Task.sleep(for: .milliseconds(delay))
                }
                return resolvedHosts?[host]
            },
            openURL: { url in
                do {
                    let handler = NSWorkspace.shared.urlForApplication(toOpen: url).flatMap { Bundle(url: $0)?.bundleIdentifier }
                    let record = OpenedURL(url: url.absoluteString, application: handler)
                    var line = try JSONEncoder().encode(record)
                    line.append(0x0A)
                    if FileManager.default.fileExists(atPath: receipt.path) {
                        let file = try FileHandle(forWritingTo: receipt)
                        defer { try? file.close() }
                        try file.seekToEnd()
                        try file.write(contentsOf: line)
                    } else {
                        try line.write(to: receipt, options: .withoutOverwriting)
                    }
                } catch {
                    return false
                }
                return rejectOpens != true
            }
        )
        let simulator = SimulatedLoginItems(configuration: loginItems, receipt: directory.appending(path: "login-items.jsonl"))
        return AppDelegate(dependencies: dependencies, loginItems: simulator.client, initialSurface: start, minimumWindow: minimumWindow == true)
    }

    @MainActor
    private final class SimulatedLoginItems {
        private var status: SMAppService.Status
        private var registerOutcomes: [FixtureOutcome]
        private var unregisterOutcomes: [FixtureOutcome]
        private let receipt: URL

        init(configuration: LoginItemsFixture?, receipt: URL) {
            status = configuration?.status?.value ?? .notRegistered
            registerOutcomes = configuration?.register ?? []
            unregisterOutcomes = configuration?.unregister ?? []
            self.receipt = receipt
        }

        var client: LoginItemsClient {
            LoginItemsClient(status: { self.status }, register: { try self.change(true) },
                             unregister: { try self.change(false) },
                             openSystemSettings: { self.record("openSystemSettings") })
        }

        private func change(_ enabled: Bool) throws {
            let outcome: FixtureOutcome?
            if enabled { outcome = registerOutcomes.isEmpty ? nil : registerOutcomes.removeFirst() }
            else { outcome = unregisterOutcomes.isEmpty ? nil : unregisterOutcomes.removeFirst() }
            status = outcome?.status.value ?? (enabled ? .enabled : .notRegistered)
            record(enabled ? "register" : "unregister")
            if outcome?.error == true { throw SimulationError.failure }
        }

        private func record(_ action: String) {
            let line = "{\"action\":\"\(action)\",\"status\":\(status.rawValue)}\n"
            guard let data = line.data(using: .utf8) else { return }
            if FileManager.default.fileExists(atPath: receipt.path), let file = try? FileHandle(forWritingTo: receipt) {
                defer { try? file.close() }
                _ = try? file.seekToEnd()
                try? file.write(contentsOf: data)
            } else { try? data.write(to: receipt, options: .withoutOverwriting) }
        }
        private enum SimulationError: Error { case failure }
    }

    private struct OpenedURL: Encodable {
        let url: String
        let application: String?
    }

    private enum ConfigurationError: LocalizedError {
        case missingPath
        case invalidLocation
        case favoritesUnavailable

        var errorDescription: String? {
            switch self {
            case .missingPath: "Pass an absolute path to a verification JSON file."
            case .invalidLocation: "Keep the verification configuration and data in a temporary directory."
            case .favoritesUnavailable: "Finder favorites are unavailable in this verification scenario."
            }
        }
    }
}
#endif

import Foundation
import Observation
import ServerConnectCore

struct AppDependencies {
    let storeURL: URL
    let readFavorites: @Sendable () async throws -> FinderFavoritesSnapshot
    let resolveHost: @Sendable (String) async -> String?
    let openURL: @MainActor (URL) -> Bool
}

struct ServerGroup: Identifiable {
    let id: String
    let host: String
    let isLiteralIP: Bool
    var servers: [SavedServer]
}

@MainActor
@Observable
final class AppModel {
    private(set) var store: ServerStore?
    private(set) var storageError: String?
    private(set) var resolvedIPs: [String: String] = [:]
    let dependencies: AppDependencies
    @ObservationIgnored private var hostLookups: Task<Void, Never>?

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        loadStoreIfNeeded()
    }

    var groups: [ServerGroup] {
        var groups: [ServerGroup] = []
        var indexes: [String: Int] = [:]
        for server in store?.servers ?? [] {
            let host = server.address.host
            let key = host.lowercased()
            if let index = indexes[key] {
                groups[index].servers.append(server)
            } else {
                indexes[key] = groups.count
                groups.append(ServerGroup(id: key, host: host, isLiteralIP: server.address.isLiteralIP, servers: [server]))
            }
        }
        return groups
    }

    func loadStoreIfNeeded() {
        guard store == nil else { return }
        do {
            store = try ServerStore(fileURL: dependencies.storeURL)
            storageError = nil
        } catch {
            storageError = error.localizedDescription
        }
    }

    func beginHostLookups() {
        endHostLookups()
        let hosts = groups.filter { !$0.isLiteralIP }
        guard !hosts.isEmpty else { return }
        let resolve = dependencies.resolveHost
        hostLookups = Task { [weak self] in
            await withTaskGroup(of: (String, String?).self) { tasks in
                for host in hosts {
                    tasks.addTask { (host.id, await resolve(host.id)) }
                }
                for await (id, address) in tasks {
                    if Task.isCancelled { return }
                    self?.resolvedIPs[id] = address
                }
            }
        }
    }

    func endHostLookups() {
        hostLookups?.cancel()
        hostLookups = nil
        resolvedIPs = [:]
    }
}

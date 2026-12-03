import Darwin
import Foundation
import Observation

public struct SavedServer: Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let address: ServerAddress
}

public struct ImportCandidate: Identifiable, Sendable {
    public let address: ServerAddress
    public var name: String
    public var id: ServerAddress { address }

    fileprivate let initialName: String?

    public init(address: ServerAddress, name: String) {
        self.init(address: address, name: name, initialName: nil)
    }

    fileprivate init(address: ServerAddress, name: String, initialName: String?) {
        self.address = address
        self.name = name
        self.initialName = initialName
    }
}

public struct ImportPreview: Sendable {
    public let candidates: [ImportCandidate]
    public let skippedCount: Int
}

public struct ImportSummary: Equatable, Sendable {
    public let added: Int
    public let renamed: Int
    public let alreadySaved: Int
}

public enum ServerStoreError: LocalizedError {
    case invalidName
    case duplicateAddress
    case missingServer
    case unreadableStore
    case unableToSave
    case changedOnDisk

    public var errorDescription: String? {
        switch self {
        case .invalidName:
            "Enter a display name."
        case .duplicateAddress:
            "This server address is already saved."
        case .missingServer:
            "This server is no longer in the saved list."
        case .unreadableStore:
            "The saved servers file is unreadable or contains invalid data. Check servers.json in Application Support."
        case .unableToSave:
            "The server changes could not be saved. Check that the app can write to its folder in Application Support."
        case .changedOnDisk:
            "Saved servers changed. Quit and reopen Mac Server Connect, then try again."
        }
    }
}

@MainActor
@Observable
public final class ServerStore {
    public private(set) var servers: [SavedServer]
    private let fileURL: URL
    @ObservationIgnored private var persistedData: Data?

    private struct Record: Codable {
        let id: UUID
        let name: String
        let address: String
    }

    public init(fileURL: URL) throws {
        self.fileURL = fileURL

        do {
            let data = try Self.readStoredData(at: fileURL)
            persistedData = data
            guard let data else {
                servers = []
                return
            }

            let records = try JSONDecoder().decode([Record].self, from: data)
            let saved = try records.map { record in
                SavedServer(
                    id: record.id,
                    name: try Self.validatedName(record.name),
                    address: try ServerAddress(record.address)
                )
            }
            guard Set(saved.map(\.id)).count == saved.count,
                  Set(saved.map(\.address)).count == saved.count
            else {
                throw ServerStoreError.unreadableStore
            }
            servers = saved
        } catch {
            throw ServerStoreError.unreadableStore
        }
    }

    public func add(name: String, address: String) throws {
        let name = try Self.validatedName(name)
        let address = try ServerAddress(address)
        guard !servers.contains(where: { $0.address == address }) else {
            throw ServerStoreError.duplicateAddress
        }

        try persist(servers + [SavedServer(id: UUID(), name: name, address: address)])
    }

    public func rename(id: UUID, name: String) throws {
        let name = try Self.validatedName(name)
        guard let index = servers.firstIndex(where: { $0.id == id }) else {
            throw ServerStoreError.missingServer
        }
        let server = servers[index]
        guard name != server.name else { return }

        var proposed = servers
        proposed[index] = SavedServer(id: id, name: name, address: server.address)
        try persist(proposed)
    }

    public func prepareImport(_ snapshot: FinderFavoritesSnapshot) -> ImportPreview {
        let savedByAddress = Dictionary(uniqueKeysWithValues: servers.map { ($0.address, $0) })
        var seen = Set<ServerAddress>()
        var candidates: [ImportCandidate] = []
        var skippedCount = snapshot.unreadableCount

        for original in snapshot.urls {
            guard let address = try? ServerAddress(original) else {
                skippedCount += 1
                continue
            }
            guard seen.insert(address).inserted else { continue }

            let saved = savedByAddress[address]
            let name = saved?.name ?? address.suggestedName
            candidates.append(ImportCandidate(
                address: saved?.address ?? address,
                name: name,
                initialName: name
            ))
        }

        return ImportPreview(candidates: candidates, skippedCount: skippedCount)
    }

    public func saveImport(_ candidates: [ImportCandidate]) throws -> ImportSummary {
        let names = try candidates.map { try Self.validatedName($0.name) }
        var proposed = servers
        let savedIndices = Dictionary(uniqueKeysWithValues: servers.enumerated().map { ($0.element.address, $0.offset) })
        var seen = Set<ServerAddress>()
        var added = 0
        var renamed = 0
        var alreadySaved = 0

        for (candidate, name) in zip(candidates, names) {
            guard seen.insert(candidate.address).inserted else { continue }

            if let index = savedIndices[candidate.address] {
                let saved = proposed[index]
                // A draft can outlive a rename. Preserve the current name unless the draft was edited.
                if name == saved.name || name == candidate.initialName {
                    alreadySaved += 1
                } else {
                    proposed[index] = SavedServer(id: saved.id, name: name, address: saved.address)
                    renamed += 1
                }
            } else {
                proposed.append(SavedServer(id: UUID(), name: name, address: candidate.address))
                added += 1
            }
        }

        if added > 0 || renamed > 0 {
            try persist(proposed)
        }
        return ImportSummary(added: added, renamed: renamed, alreadySaved: alreadySaved)
    }

    private static func validatedName(_ input: String) throws -> String {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ServerStoreError.invalidName }
        return name
    }

    private static func readStoredData(at url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private func persist(_ proposed: [SavedServer]) throws {
        do {
            let records = proposed.map { Record(id: $0.id, name: $0.name, address: $0.address.original) }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let data = try encoder.encode(records)
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            // Atomic writes replace the data file, so the lock needs a separate, stable inode.
            let lockURL = directory.appendingPathComponent(".\(fileURL.lastPathComponent).lock")
            let lock = open(lockURL.path, O_WRONLY | O_CREAT | O_EXLOCK | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
            guard lock >= 0 else { throw ServerStoreError.unableToSave }
            defer { close(lock) }

            guard try Self.readStoredData(at: fileURL) == persistedData else {
                throw ServerStoreError.changedOnDisk
            }
            try data.write(to: fileURL, options: .atomic)
            persistedData = data
        } catch ServerStoreError.changedOnDisk {
            throw ServerStoreError.changedOnDisk
        } catch {
            throw ServerStoreError.unableToSave
        }

        servers = proposed
    }
}

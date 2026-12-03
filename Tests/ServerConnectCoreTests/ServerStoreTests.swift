import Foundation
import Testing

@testable import ServerConnectCore

@MainActor
struct ServerStoreTests {
    @Test
    func addsRenamesAndReloadsOriginalAddress() throws {
        try withTemporaryStore { url in
            let store = try ServerStore(fileURL: url)
            #expect(store.servers.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: url.path))

            try store.add(name: "  File Server  ", address: "SMB://Storage.local/Team%20Files")
            let saved = try #require(store.servers.first)
            #expect(saved.name == "File Server")
            #expect(throws: ServerStoreError.invalidName) {
                try store.add(name: "  \n", address: "vnc://storage.local")
            }
            #expect(throws: ServerStoreError.duplicateAddress) {
                try store.add(name: "Duplicate", address: "smb://STORAGE.LOCAL/Team%20Files")
            }
            #expect(throws: ServerStoreError.invalidName) {
                try store.rename(id: saved.id, name: "  \n")
            }

            try store.rename(id: saved.id, name: "Team Files")
            let reloaded = try ServerStore(fileURL: url)
            let renamed = try #require(reloaded.servers.first)
            #expect(reloaded.servers.count == 1)
            #expect(renamed.id == saved.id)
            #expect(renamed.name == "Team Files")
            #expect(renamed.address.original == "SMB://Storage.local/Team%20Files")
            #expect(renamed.address.url.absoluteString == saved.address.original)
        }
    }

    @Test
    func preparesImportAndPreservesUnrelatedRowsAndOriginals() throws {
        try withTemporaryStore { url in
            let store = try ServerStore(fileURL: url)
            try store.add(name: "Remote Screen", address: "VNC://screen.local")
            try store.add(name: "Unrelated", address: "smb://other.local/Share")

            let snapshot = FinderFavoritesSnapshot(
                urls: [
                    "vnc://SCREEN.LOCAL/",
                    "vnc://screen.local",
                    "smb://storage.local/Team%20Files",
                    "smb://STORAGE.LOCAL/Team%20Files",
                    "ftp://storage.local/",
                    "smb://user@storage.local/",
                    "smb://storage.local/Bad%"
                ],
                unreadableCount: 2
            )
            let preview = store.prepareImport(snapshot)
            #expect(preview.skippedCount == 5)
            #expect(preview.candidates.count == 2)
            #expect(preview.candidates.map(\.address.original) == [
                "VNC://screen.local", "smb://storage.local/Team%20Files"
            ])
            #expect(preview.candidates.map(\.name) == ["Remote Screen", "storage.local · SMB · Team Files"])
            #expect(store.servers.map(\.name) == ["Remote Screen", "Unrelated"])

            var candidates = preview.candidates
            candidates[0].name = "  Workstation  "
            let summary = try store.saveImport(candidates)
            #expect(summary == ImportSummary(added: 1, renamed: 1, alreadySaved: 0))

            let reloaded = try ServerStore(fileURL: url)
            #expect(reloaded.servers.map(\.name) == ["Workstation", "Unrelated", "storage.local · SMB · Team Files"])
            #expect(reloaded.servers.map(\.address.original) == [
                "VNC://screen.local", "smb://other.local/Share", "smb://storage.local/Team%20Files"
            ])

            let marker = Date(timeIntervalSince1970: 1_650_000_000)
            try FileManager.default.setAttributes([.modificationDate: marker], ofItemAtPath: url.path)
            let unchanged = reloaded.prepareImport(snapshot)
            let secondSummary = try reloaded.saveImport(unchanged.candidates)
            #expect(secondSummary == ImportSummary(added: 0, renamed: 0, alreadySaved: 2))
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            #expect(attributes[.modificationDate] as? Date == marker)
        }
    }

    @Test
    func savesMixedBatchAndPreservesUneditedCurrentName() throws {
        try withTemporaryStore { url in
            let store = try ServerStore(fileURL: url)
            try store.add(name: "Screen", address: "vnc://screen.local")
            try store.add(name: "Shares", address: "smb://storage.local")
            let stored = store.servers
            let snapshot = FinderFavoritesSnapshot(
                urls: ["VNC://SCREEN.LOCAL/", "SMB://STORAGE.LOCAL/", "smb://storage.local/Work"],
                unreadableCount: 0
            )
            var candidates = store.prepareImport(snapshot).candidates
            #expect(candidates.count == 3)
            try store.rename(id: stored[0].id, name: "Current")
            candidates[1].name = "New Shares Name"
            let summary = try store.saveImport(candidates)
            #expect(summary == ImportSummary(added: 1, renamed: 1, alreadySaved: 1))
            #expect(store.servers.map(\.name) == ["Current", "New Shares Name", "storage.local · SMB · Work"])
            #expect(store.servers.prefix(2).map(\.id) == stored.map(\.id))
        }
    }

    @Test
    func emptyOrInvalidImportMakesNoChanges() throws {
        try withTemporaryStore { url in
            let store = try ServerStore(fileURL: url)
            let empty = store.prepareImport(FinderFavoritesSnapshot(urls: [], unreadableCount: 0))
            let unsupported = store.prepareImport(FinderFavoritesSnapshot(
                urls: ["https://server.local/", "vnc://server.local#fragment"],
                unreadableCount: 1
            ))
            #expect(empty.candidates.isEmpty)
            #expect(empty.skippedCount == 0)
            #expect(unsupported.candidates.isEmpty)
            #expect(unsupported.skippedCount == 3)
            #expect(try store.saveImport(unsupported.candidates) == ImportSummary(added: 0, renamed: 0, alreadySaved: 0))

            var candidates = store.prepareImport(FinderFavoritesSnapshot(
                urls: ["smb://storage.local/Work", "vnc://screen.local"],
                unreadableCount: 0
            )).candidates
            #expect(candidates.count == 2)
            candidates[1].name = " \n "
            #expect(throws: ServerStoreError.invalidName) {
                try store.saveImport(candidates)
            }
            #expect(store.servers.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }
    }

    @Test
    func rejectedWriteDoesNotPublishChanges() throws {
        try withTemporaryStore { url in
            let store = try ServerStore(fileURL: url)
            try store.add(name: "Original", address: "VNC://screen.local")
            let saved = try #require(store.servers.first)
            let originalData = try Data(contentsOf: url)

            let retained = url.deletingLastPathComponent().appendingPathComponent("retained.json")
            try FileManager.default.moveItem(at: url, to: retained)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            let blocker = url.appendingPathComponent("blocker")
            try Data("occupied".utf8).write(to: blocker)

            #expect(throws: ServerStoreError.unableToSave) {
                try store.add(name: "New", address: "vnc://other.local")
            }
            #expect(throws: ServerStoreError.unableToSave) {
                try store.rename(id: saved.id, name: "Changed")
            }
            #expect(throws: ServerStoreError.unableToSave) {
                try store.saveImport([
                    ImportCandidate(address: try ServerAddress("smb://storage.local"), name: "Added"),
                    ImportCandidate(address: try ServerAddress("vnc://SCREEN.LOCAL/"), name: "Changed")
                ])
            }
            #expect(store.servers.map(\.id) == [saved.id])
            #expect(store.servers.map(\.name) == ["Original"])
            #expect(store.servers.map(\.address.original) == ["VNC://screen.local"])
            #expect(try Data(contentsOf: retained) == originalData)
            #expect(try Data(contentsOf: blocker) == Data("occupied".utf8))
        }
    }

    @Test
    func concurrentStoresCannotReplaceNewerData() throws {
        try withTemporaryStore { url in
            let first = try ServerStore(fileURL: url)
            let second = try ServerStore(fileURL: url)

            try first.add(name: "First", address: "vnc://first.local")
            #expect(throws: ServerStoreError.changedOnDisk) {
                try second.add(name: "Second", address: "vnc://second.local")
            }
            #expect(second.servers.isEmpty)

            let reloaded = try ServerStore(fileURL: url)
            let saved = try #require(reloaded.servers.first)
            #expect(saved.name == "First")
            try reloaded.add(name: "Second", address: "vnc://second.local")

            #expect(throws: ServerStoreError.changedOnDisk) {
                try first.rename(id: saved.id, name: "Stale Rename")
            }
            #expect(first.servers.map(\.name) == ["First"])
            #expect(try ServerStore(fileURL: url).servers.map(\.name) == ["First", "Second"])
        }
    }

    @Test(arguments: [
        "invalid JSON",
        """
        [
          {"id":"00000000-0000-4000-8000-000000000001","name":"A","address":"vnc://server.local"},
          {"id":"00000000-0000-4000-8000-000000000002","name":"B","address":"VNC://SERVER.LOCAL/"}
        ]
        """,
        """
        [
          {"id":"00000000-0000-4000-8000-000000000001","name":"A","address":"vnc://server.local"},
          {"id":"00000000-0000-4000-8000-000000000001","name":"B","address":"smb://server.local"}
        ]
        """
    ])
    func unreadableOrInvalidStoreIsPreserved(_ contents: String) throws {
        try withTemporaryStore { url in
            let invalid = Data(contents.utf8)
            try invalid.write(to: url)
            #expect(throws: ServerStoreError.unreadableStore) { try ServerStore(fileURL: url) }
            #expect(try Data(contentsOf: url) == invalid)
        }
    }

    private func withTemporaryStore(_ run: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try run(folder.appendingPathComponent("servers.json"))
    }
}

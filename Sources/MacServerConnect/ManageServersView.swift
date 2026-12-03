import AppKit
import ServerConnectCore
import SwiftUI

struct ManageServersView: View {
    let model: AppModel
    let onTitleChange: (String) -> Void
    let done: () -> Void

    private enum Screen: Equatable {
        case manager
        case loadingImport
        case reviewImport
        case importResult
        case add
        case rename(UUID)

        var title: String {
            switch self {
            case .manager: "Manage Servers"
            case .loadingImport, .reviewImport, .importResult: "Import Finder Favorites"
            case .add: "Add Server"
            case .rename: "Rename Server"
            }
        }
    }

    private enum Control: Hashable {
        case importFavorites
        case addServer
        case rename(UUID)
        case retry
        case cancel
        case name
        case address
        case favorite(Int)
    }

    @State private var screen: Screen = .manager
    @State private var managerFocus: Control = .importFavorites
    @FocusState private var focus: Control?
    @State private var name = ""
    @State private var address = ""
    @State private var candidates: [ImportCandidate] = []
    @State private var skippedCount = 0
    @State private var importTask: Task<Void, Never>?
    @State private var importMessage = ""
    @State private var notice: String?
    @State private var errorMessage: String?
    @State private var validationFocus: Control?

    var body: some View {
        Group {
            switch screen {
            case .manager:
                manager
            case .loadingImport:
                loading
            case .reviewImport:
                importReview
            case .importResult:
                importResult
            case .add, .rename:
                editor
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: screen, initial: true) { _, screen in
            onTitleChange(screen.title)
            Task { @MainActor in
                await Task.yield()
                guard self.screen == screen else { return }
                switch screen {
                case .manager:
                    focus = model.store == nil ? .retry : managerFocus
                case .loadingImport, .importResult:
                    focus = .cancel
                case .reviewImport:
                    focus = .favorite(0)
                case .add, .rename:
                    focus = .name
                }
            }
        }
        .onDisappear { importTask?.cancel() }
        .onExitCommand {
            if screen == .manager {
                done()
            } else {
                cancel()
            }
        }
    }

    private var manager: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button(action: beginImport) {
                    Label("Import Finder Favorites…", systemImage: "arrow.down.to.line")
                }
                .focused($focus, equals: .importFavorites)
                .disabled(model.store == nil)

                Button(action: beginAdd) {
                    Label("Add Server…", systemImage: "plus")
                }
                .focused($focus, equals: .addServer)
                .disabled(model.store == nil)

                Spacer(minLength: 0)

                Button("Done", action: done)
            }
            Divider()

            if let storageError = model.storageError {
                VStack(alignment: .leading, spacing: 8) {
                    problem(storageError)
                    Button("Try Again") {
                        model.loadStoreIfNeeded()
                        if model.store != nil {
                            focus = .importFavorites
                        }
                    }
                    .focused($focus, equals: .retry)
                }
            } else if model.groups.isEmpty {
                Text("No servers saved yet.")
                    .foregroundStyle(.secondary)
            } else {
                managedServers
            }
        }
        .defaultFocus($focus, model.store == nil ? .retry : managerFocus)
    }

    private var managedServers: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    if let notice {
                        Text(notice)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    ForEach(model.groups) { group in
                        if group.id != model.groups.first?.id {
                            Divider()
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(group.host)
                                .font(.callout.weight(.semibold))
                                .accessibilityAddTraits(.isHeader)
                                .fixedSize(horizontal: false, vertical: true)
                            ForEach(group.servers) { server in
                                managedRow(server)
                                    .id(server.id)
                            }
                        }
                    }
                }
                .padding(.trailing, 4)
            }
            .onChange(of: focus, initial: true) { _, control in
                if case let .rename(id) = control {
                    scroll.scrollTo(id)
                }
            }
        }
    }

    private func managedRow(_ server: SavedServer) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(server.name)
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
                addressLabel(server.address.original)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            Button("Rename…") {
                managerFocus = .rename(server.id)
                name = server.name
                address = server.address.original
                notice = nil
                screen = .rename(server.id)
            }
            .focused($focus, equals: .rename(server.id))
            .accessibilityLabel("Rename \(server.name)")
            .accessibilityHint(server.address.original)
        }
        .padding(.vertical, 3)
    }

    private var loading: some View {
        VStack(alignment: .leading) {
            ProgressView("Reading Finder favorites…")
                .controlSize(.small)
            Spacer()
            formActions {}
        }
        .defaultFocus($focus, .cancel)
    }

    private var importResult: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(importMessage)
                .fixedSize(horizontal: false, vertical: true)
            if skippedCount > 0 {
                skippedMessage
            }
            Spacer()
            formActions {
                Button("Add Server…", action: beginAdd)
            }
        }
        .defaultFocus($focus, .cancel)
    }

    private var importReview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(candidates.count == 1 ? "1 favorite found in Finder. Give it a name." :
                    "\(candidates.count) favorites found in Finder. Give each connection a name.")
                .fixedSize(horizontal: false, vertical: true)
            if skippedCount > 0 {
                skippedMessage
            }

            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(candidates.indices, id: \.self) { index in
                            Divider()
                            HStack(spacing: 12) {
                                addressLabel(candidates[index].address.original)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                TextField("Name for \(candidates[index].address.original)", text: $candidates[index].name)
                                    .labelsHidden()
                                    .focused($focus, equals: .favorite(index))
                                    .frame(maxWidth: .infinity)
                            }
                            .padding(.vertical, 7)
                            .id(index)
                        }
                    }
                    .padding(.trailing, 4)
                }
                .onChange(of: focus) { _, control in
                    if case let .favorite(index) = control {
                        scroll.scrollTo(index)
                    }
                }
            }

            if let errorMessage {
                problem(errorMessage)
            }
            formActions {
                Button("Import Favorites", action: saveImport)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .defaultFocus($focus, validationFocus ?? .favorite(0))
        .onSubmit(saveImport)
    }

    private var skippedMessage: some View {
        Text(skippedCount == 1 ? "Skipped 1 favorite with an unreadable or unsupported address." :
                "Skipped \(skippedCount) favorites with unreadable or unsupported addresses.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel("Name")
                        TextField("Name", text: $name)
                            .labelsHidden()
                            .focused($focus, equals: .name)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel("Server address")
                        if screen == .add {
                            TextField("Server address", text: $address, prompt: Text("smb://server.example/share"))
                                .labelsHidden()
                                .font(.body.monospaced())
                                .disableAutocorrection(true)
                                .focused($focus, equals: .address)
                        } else {
                            addressLabel(address)
                        }
                    }

                    if let errorMessage {
                        problem(errorMessage)
                    }
                }
                .padding(.trailing, 4)
            }
            formActions {
                Button(screen == .add ? "Add Server" : "Save Name", action: saveEdit)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .defaultFocus($focus, validationFocus ?? .name)
        .onSubmit(saveEdit)
    }

    private func formActions<Actions: View>(@ViewBuilder _ actions: () -> Actions) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            Button("Cancel", action: cancel)
                .keyboardShortcut(.cancelAction)
                .focused($focus, equals: .cancel)
            actions()
        }
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.callout.weight(.semibold))
    }

    private func addressLabel(_ address: String) -> some View {
        Text(address)
            .font(.callout.monospaced())
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private func problem(_ message: String) -> some View {
        Text(message)
            .font(.callout)
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.updatesFrequently)
    }

    private func beginImport() {
        guard let store = model.store else { return }
        managerFocus = .importFavorites
        notice = nil
        screen = .loadingImport
        importTask = Task {
            do {
                let snapshot = try await model.dependencies.readFavorites()
                guard !Task.isCancelled else { return }
                let preview = store.prepareImport(snapshot)
                candidates = preview.candidates
                skippedCount = preview.skippedCount
                if candidates.isEmpty {
                    importMessage = skippedCount == 0 ?
                        "Finder has no favorite servers. You can add a server by entering its address." :
                        "No Finder favorites could be imported. You can add a server by entering its address."
                    screen = .importResult
                } else {
                    screen = .reviewImport
                }
            } catch {
                guard !Task.isCancelled else { return }
                importMessage = "Couldn’t read Finder favorites. You can still add a server by entering its address."
                screen = .importResult
                AccessibilityNotification.Announcement(importMessage).post()
            }
        }
    }

    private func saveImport() {
        guard screen == .reviewImport, let store = model.store else { return }
        if let missing = candidates.firstIndex(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            report("Enter a name for this favorite.", focus: .favorite(missing))
            return
        }
        do {
            let summary = try store.saveImport(candidates)
            let parts: [String] = [
                summary.added == 1 ? "1 favorite imported" : "\(summary.added) favorites imported",
                summary.renamed == 1 ? "1 name updated" : "\(summary.renamed) names updated"
            ]
            let updates = zip([summary.added, summary.renamed], parts).filter { $0.0 > 0 }.map { $0.1 }
            finish(updates.isEmpty ? "All listed Finder favorites are already saved." : updates.joined(separator: ", ") + ".")
        } catch {
            report(error.localizedDescription)
        }
    }

    private func beginAdd() {
        managerFocus = .addServer
        notice = nil
        errorMessage = nil
        validationFocus = nil
        name = ""
        address = ""
        screen = .add
    }

    private func saveEdit() {
        guard let store = model.store else { return }
        let savedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            switch screen {
            case .rename(let id):
                try store.rename(id: id, name: name)
                finish("Renamed to \(savedName).", focus: .rename(id))
            case .add:
                try store.add(name: name, address: address)
                let row = store.servers.last.map { Control.rename($0.id) }
                finish("\(savedName) added.", focus: row)
            default:
                break
            }
        } catch ServerStoreError.invalidName {
            report("Enter a name for this server.", focus: .name)
        } catch ServerStoreError.duplicateAddress {
            report("This address is already saved. Use Rename to change its name.", focus: .address)
        } catch let error as ServerAddressError {
            report(error.localizedDescription, focus: .address)
        } catch {
            report(error.localizedDescription)
        }
    }

    private func finish(_ message: String, focus nextFocus: Control? = nil) {
        if let nextFocus {
            managerFocus = nextFocus
        }
        returnToManager()
        notice = message
        AccessibilityNotification.Announcement(message).post()
    }

    private func cancel() {
        returnToManager()
    }

    private func returnToManager() {
        importTask?.cancel()
        importTask = nil
        candidates = []
        skippedCount = 0
        importMessage = ""
        errorMessage = nil
        validationFocus = nil
        name = ""
        address = ""
        screen = .manager
    }

    private func report(_ message: String, focus nextFocus: Control? = nil) {
        errorMessage = message
        if let nextFocus {
            validationFocus = nextFocus
            Task { @MainActor in
                await Task.yield()
                if validationFocus == nextFocus {
                    focus = nextFocus
                }
            }
        }
        AccessibilityNotification.Announcement(message).post()
    }
}

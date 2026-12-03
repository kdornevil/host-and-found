import AppKit
import ServiceManagement
import SwiftUI

struct LoginItemsClient {
    var status: () -> SMAppService.Status
    var register: () throws -> Void
    var unregister: () throws -> Void
    var openSystemSettings: () -> Void

    static var live: Self {
        Self(status: { SMAppService.mainApp.status },
             register: { try SMAppService.mainApp.register() },
             unregister: { try SMAppService.mainApp.unregister() },
             openSystemSettings: { SMAppService.openSystemSettingsLoginItems() })
    }
}

@MainActor
final class LoginSettingsModel: ObservableObject {
    @Published private(set) var status: SMAppService.Status = .notRegistered
    @Published private(set) var failure = false
    private var requested: Bool?
    let client: LoginItemsClient
    init(client: LoginItemsClient) { self.client = client }

    var enabled: Bool { status == .enabled }
    var usable: Bool { status == .enabled || status == .notRegistered || status == .notFound }
    var approval: Bool { status == .requiresApproval }

    func refresh() {
        let oldApproval = approval
        status = client.status()
        if approval || requested.map({ $0 == enabled && usable }) == true {
            failure = false
            requested = nil
        }
        if approval && !oldApproval { announce("Allow Mac Server Connect in Login Items to open it when you sign in.") }
    }

    func setEnabled(_ value: Bool) {
        requested = value
        do {
            if value { try client.register() } else { try client.unregister() }
        } catch { /* The system's read-back state determines the feedback. */ }
        refresh()
        if !approval && !(usable && enabled == value) {
            failure = true
            announce("Couldn’t change Open at Login. Try the switch again.")
        } else {
            failure = false
            requested = nil
        }
    }

    private func announce(_ message: String) {
        AccessibilityNotification.Announcement(message).post()
    }
}

struct LoginSettingsView: View {
    @ObservedObject var model: LoginSettingsModel
    private let help = "Show Mac Server Connect in the menu bar when you sign in."

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Open at Login").fontWeight(.semibold)
                    Text(help).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Toggle("Open at Login", isOn: Binding(get: { model.enabled }, set: { model.setEnabled($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .focusable()
                    .onKeyPress(keys: [.space, .return], phases: .down) { _ in
                        guard model.usable else { return .ignored }
                        model.setEnabled(!model.enabled)
                        return .handled
                    }
                    .disabled(!model.usable)
                    .accessibilityLabel("Open at Login")
                    .accessibilityHint(help)
            }
            if model.approval {
                Text("Allow Mac Server Connect in Login Items to open it when you sign in.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open System Settings", action: model.client.openSystemSettings)
                    .focusable()
                    .onKeyPress(keys: [.space, .return], phases: .down) { _ in
                        model.client.openSystemSettings()
                        return .handled
                    }
            } else if model.failure {
                Text("Couldn’t change Open at Login. Try the switch again.")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !model.usable {
                Text("Open at Login is unavailable. Try again later.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

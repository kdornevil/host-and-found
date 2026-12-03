import AppKit
import ServerConnectCore
import SwiftUI

struct SavedServersView: View {
    let model: AppModel
    let manage: () -> Void
    let settings: () -> Void
    let close: () -> Void

    private enum Control: Hashable {
        case server(UUID)
        case manage
        case settings
        case quit
    }

    @FocusState private var focus: Control?
    @State private var listHeight: CGFloat?
    @State private var failedServerName: String?

    var body: some View {
        let groups = model.groups
        VStack(alignment: .leading, spacing: 5) {
            Text("Saved Servers")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 7)

            Divider()

            if let storageError = model.storageError {
                Text(storageError)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 7)
            } else if groups.isEmpty {
                Text("No servers saved yet.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(7)
            } else {
                connectionList(groups)
            }

            if let failedServerName {
                VStack(alignment: .leading, spacing: 2) {
                    Text("macOS couldn’t open \(failedServerName).")
                        .lineLimit(2)
                    Text("Check the address in Manage Servers.")
                }
                .font(.callout)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 7)
            }

            Divider()

            keyboardButton(.manage, action: manage) {
                menuLabel("Manage Servers…", icon: "gearshape")
            }

            keyboardButton(.settings, action: settings) {
                menuLabel("Settings…", icon: "slider.horizontal.3")
            }

            keyboardButton(.quit, action: { NSApp.terminate(nil) }) {
                menuLabel("Quit Mac Server Connect", icon: "power")
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(8)
        .frame(width: 344)
        .fixedSize(horizontal: true, vertical: true)
        .defaultFocus($focus, .manage)
        .onExitCommand(perform: close)
    }

    private func connectionList(_ groups: [ServerGroup]) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(groups) { group in
                        if group.id != groups.first?.id {
                            Divider()
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            groupHeading(group)
                            ForEach(group.servers) { server in
                                connectionButton(server)
                                    .id(server.id)
                            }
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { listHeight = $0 }
            }
            .frame(height: min(listHeight ?? estimatedHeight(groups), 320))
            .onChange(of: focus) { _, control in
                if case let .server(id) = control {
                    scroll.scrollTo(id)
                }
            }
        }
    }

    private func estimatedHeight(_ groups: [ServerGroup]) -> CGFloat {
        let connections = groups.reduce(0) { $0 + $1.servers.count }
        return CGFloat(groups.count * 24 + connections * 29)
    }

    private func groupHeading(_ group: ServerGroup) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                hostLabel(group)
                    .fixedSize()
                Spacer(minLength: 0)
                if let ip = model.resolvedIPs[group.id] {
                    ipLabel(ip)
                        .fixedSize()
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                hostLabel(group)
                if let ip = model.resolvedIPs[group.id] {
                    ipLabel(ip)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func hostLabel(_ group: ServerGroup) -> some View {
        Text(group.host)
            .font(.callout.weight(.semibold))
            .fontDesign(group.isLiteralIP ? .monospaced : .default)
    }

    private func ipLabel(_ ip: String) -> some View {
        Text(ip)
            .font(.caption.monospaced())
            .foregroundStyle(.secondary)
    }

    private func connectionButton(_ server: SavedServer) -> some View {
        let isScreenSharing = server.address.url.scheme?.lowercased() == "vnc"
        return keyboardButton(.server(server.id), action: {
            if model.dependencies.openURL(server.address.url) {
                close()
            } else {
                failedServerName = server.name
                AccessibilityNotification.Announcement(
                    "macOS couldn’t open \(server.name). Check the address in Manage Servers."
                ).post()
            }
        }) {
            menuLabel(server.name, icon: isScreenSharing ? "display" : "folder", showsArrow: true)
        }
        .accessibilityValue(server.address.original)
        .accessibilityHint("Opens this address in its macOS app.")
    }

    private func keyboardButton<Label: View>(
        _ control: Control,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action, label: label)
            .buttonStyle(MenuRowStyle(focused: focus == control))
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: control)
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                action()
                return .handled
            }
    }

    private func menuLabel(_ title: String, icon: String, showsArrow: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 15)
                .accessibilityHidden(true)
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if showsArrow {
                Image(systemName: "arrow.up.right")
                    .foregroundStyle(.secondary)
                    .font(.caption2)
                    .accessibilityHidden(true)
            }
        }
        .font(.callout)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .frame(minHeight: 24)
        .contentShape(.rect)
    }
}

private struct MenuRowStyle: ButtonStyle {
    let focused: Bool

    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration, focused: focused)
    }

    private struct Row: View {
        let configuration: Configuration
        let focused: Bool
        @State private var hovered = false

        var body: some View {
            configuration.label
                .background {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.accentColor.opacity(configuration.isPressed ? 0.24 : (hovered ? 0.13 : 0)))
                }
                .overlay {
                    if focused {
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(Color.accentColor, lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }
                .onHover { hovered = $0 }
        }
    }
}

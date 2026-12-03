import AppKit
import ServerConnectCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let dependencies: AppDependencies
    private let loginModel: LoginSettingsModel
    private var settingsWindow: NSWindow?
    private let initialSurface: InitialSurface?
    private let minimumWindow: Bool
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var managementWindow: NSWindow?
    private lazy var model = AppModel(dependencies: dependencies)

    enum InitialSurface: String, Decodable {
        case menu
        case manager
    }

    init(dependencies: AppDependencies, loginItems: LoginItemsClient, initialSurface: InitialSurface? = nil, minimumWindow: Bool = false) {
        self.dependencies = dependencies
        self.loginModel = LoginSettingsModel(client: loginItems)
        self.initialSurface = initialSurface
        self.minimumWindow = minimumWindow
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem = statusItem
        if let button = statusItem.button {
            button.image = IconArtwork.menuImage()
            button.toolTip = "Mac Server Connect"
            button.setAccessibilityLabel("Mac Server Connect")
            button.target = self
            button.action = #selector(togglePopover)
        }
        popover.behavior = .transient
        popover.delegate = self

        switch initialSurface {
        case .menu:
            showPopover()
        case .manager:
            showManager()
        case nil:
            break
        }
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.close()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem?.button, !popover.isShown else { return }
        model.loadStoreIfNeeded()
        let view = SavedServersView(model: model, manage: { [weak self] in
            self?.showManager()
        }, settings: { [weak self] in
            self?.showSettings()
        }, close: { [weak self] in
            self?.popover.close()
        })
        popover.contentViewController = NSHostingController(rootView: view)
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        model.beginHostLookups()
    }

    func popoverDidShow(_ notification: Notification) {
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        model.endHostLookups()
    }

    private func showManager() {
        popover.close()
        if let managementWindow {
            NSApp.activate()
            if managementWindow.isMiniaturized {
                managementWindow.deminiaturize(nil)
            }
            managementWindow.makeKeyAndOrderFront(nil)
            return
        }
        model.loadStoreIfNeeded()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 360),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        managementWindow = window
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.title = "Manage Servers"
        let view = ManageServersView(model: model, onTitleChange: { [weak window] title in
            window?.title = title
        }, done: { [weak self] in
            self?.managementWindow?.close()
            self?.showPopover()
        })
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = []
        window.contentViewController = controller
        let minimum = NSSize(width: 450, height: 300)
        window.contentMinSize = minimum
        window.setContentSize(minimumWindow ? minimum : NSSize(width: 540, height: 360))
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func showSettings() {
        popover.close()
        loginModel.refresh()
        if let settingsWindow {
            NSApp.activate()
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }
        let window = SettingsWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 140),
                                    styleMask: [.titled, .closable], backing: .buffered, defer: false)
        settingsWindow = window
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.title = "Settings"
        let controller = NSHostingController(rootView: LoginSettingsView(model: loginModel))
        controller.sizingOptions = []
        window.contentViewController = controller
        window.setContentSize(NSSize(width: 400, height: 140))
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if settingsWindow?.isKeyWindow == true { loginModel.refresh() }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow { loginModel.refresh() }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === managementWindow { managementWindow = nil }
        if window === settingsWindow { settingsWindow = nil }
    }
}

private final class SettingsWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

import AppKit
import ServerConnectCore

func liveDependencies() -> AppDependencies {
    let directory = URL.applicationSupportDirectory.appending(path: "Mac Server Connect", directoryHint: .isDirectory)
    return AppDependencies(
        storeURL: directory.appending(path: "servers.json", directoryHint: .notDirectory),
        readFavorites: FinderFavorites.read,
        resolveHost: HostResolver.resolve,
        openURL: { NSWorkspace.shared.open($0) }
    )
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate: AppDelegate
#if DEBUG
if CommandLine.arguments.contains("--verification-config") {
    do {
        let (config, directory) = try VerificationConfiguration.load(arguments: CommandLine.arguments)
        delegate = try config.makeDelegate(in: directory)
    } catch {
        FileHandle.standardError.write(Data("Could not start verification: \(error.localizedDescription)\n".utf8))
        exit(EXIT_FAILURE)
    }
} else {
    delegate = AppDelegate(dependencies: liveDependencies(), loginItems: .live)
}
#else
delegate = AppDelegate(dependencies: liveDependencies(), loginItems: .live)
#endif
app.delegate = delegate
app.run()

import SwiftUI
import AppKit
import CodeRelayClient
import CodeRelayKit

@main
struct CodeRelayMacApp: App {

    /// Platform-scoped server bookmark storage. No legacy key; Mac app
    /// shipped with the current key from day one.
    static let savedConnections = SavedConnectionStore(
        key: "com.clauderelay.mac.savedConnections"
    )

    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var pendingPairing: PairingURL?
    @State private var pendingConnectConfig: ConnectionConfig?

    var body: some Scene {
        WindowGroup("Code[Relay]", id: MainWindowPresenter.sceneId) {
            MainWindow()
                .frame(minWidth: 800, minHeight: 500)
                .onOpenURL { url in
                    handleDeepLink(url)
                }
                .onReceive(PushTokenBridge.shared.$pendingDeepLink.compactMap { $0 }) { url in
                    handleDeepLink(url)
                    PushTokenBridge.shared.pendingDeepLink = nil
                }
                .sheet(item: $pendingPairing) { pairing in
                    PairWithHostSheet(
                        onPaired: { config in
                            pendingConnectConfig = config
                        },
                        prefill: pairing
                    )
                }
                .onChange(of: pendingConnectConfig) { _, config in
                    if let config {
                        NotificationCenter.default.post(
                            name: .connectToServer,
                            object: config
                        )
                        pendingConnectConfig = nil
                    }
                }
        }
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands {
            AppCommands()
        }

        MenuBarExtra {
            MenuBarDropdown()
        } label: {
            // The app icon's pane grid, as a template image so the bar tints it.
            Image("MenuBarIcon")
                .renderingMode(.template)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
        }
    }

    private func handleDeepLink(_ url: URL) {
        // Handle pairing deep links first (before any coordinator exists)
        if url.host == "pair", let pairing = PairingURL(url: url) {
            pendingPairing = pairing
            return
        }

        // Handle session deep links
        guard let link = SessionDeepLink(url: url) else { return }
        Task { @MainActor in
            guard let hub = ActiveCoordinatorRegistry.shared.hub else { return }
            _ = await hub.handleDeepLink(link)
        }
    }
}

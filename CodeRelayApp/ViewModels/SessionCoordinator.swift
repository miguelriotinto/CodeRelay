import Foundation
import CodeRelayClient
import CodeRelayKit

/// iOS-specific `SessionCoordinator`: one per enabled bookmark, built by
/// `IOSServerHubFactory`. It connects and runs the launch handshake in
/// `start()`; everything workspace-level (scenePhase, keyboard, network
/// restored) lives in `WorkspaceView` and is fanned out by the hub (D10), so
/// this class installs no observers of its own.
@MainActor
final class SessionCoordinator: SharedSessionCoordinator {

    private let config: ConnectionConfig

    // SwiftLint wants `static` on a final class, but the parent's declaration is
    // `open class var`, so the override MUST use `class`.
    // swiftlint:disable:next static_over_final_class
    override class var keyPrefix: String { "com.clauderelay" }

    override func sessionNamingTheme() -> SessionNamingTheme {
        AppSettings.shared.sessionNamingTheme
    }

    override func preferredScrollbackBytes() -> Int? {
        AppSettings.shared.hasCustomTerminalBufferSize ? AppSettings.shared.terminalBufferSize : nil
    }

    /// - Parameter ownershipKeyPrefix: per-server UserDefaults namespace from
    ///   the hub (multi-server D8); nil keeps the single-server default.
    init(config: ConnectionConfig, token: String, ownershipKeyPrefix: String? = nil) {
        self.config = config
        super.init(connection: RelayConnection(), token: token, ownershipKeyPrefix: ownershipKeyPrefix)
    }

    /// Dial, then the single-flight launch handshake (authenticate + list the
    /// sessions this client owns). `dialAndHandshake` clears the baseline
    /// before the dial on `.enable` and turns a failed first dial into a
    /// handshake retry. Mirrors the macOS subclass exactly.
    override func start(reason: SessionHandshake.Reason) async {
        await dialAndHandshake(reason: reason) {
            try await connection.connect(config: config, token: token)
        }
    }
}

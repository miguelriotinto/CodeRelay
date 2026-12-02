#if DEBUG
import Foundation
import CodeRelayClient

/// `CODERELAY_HUB_SEED=1` makes the hub publish three canned sections
/// (live-if-a-relay-answers, token-rejected, disabled) so the sidebar, tab
/// strip and management sheet can be screenshot-verified on a simulator
/// without three relays. Everything lives in an isolated `UserDefaults`
/// suite; the real bookmarks, tokens and hub state are never touched.
@MainActor
enum HubPreviewSeed {
    static var isEnabled: Bool { ProcessInfo.processInfo.environment["CODERELAY_HUB_SEED"] == "1" }
    static let suiteName = "hub-seed"

    /// Only the first bookmark has a token, so the second renders `authFailed`
    /// without a single connection attempt.
    final class Tokens: TokenProviding {
        let tokenId: UUID
        let borrowed: String?
        init(tokenId: UUID, borrowed: String?) { self.tokenId = tokenId; self.borrowed = borrowed }
        func loadToken(for connectionId: UUID) throws -> String? { connectionId == tokenId ? borrowed : nil }
    }

    /// `CODERELAY_HUB_SEED_TOKEN=<token>` (with `CODERELAY_HUB_SEED=1`) seeds ONE
    /// live server instead — the loopback relay, authenticated with that token
    /// (e.g. from `claude-relay token create --label readme-demo`) — for README
    /// screenshots of real sessions. Still the isolated suite: nothing of the
    /// real app is read or written, and the token is never stored.
    static var demoToken: String? { ProcessInfo.processInfo.environment["CODERELAY_HUB_SEED_TOKEN"] }

    static func bookmarks() -> [ConnectionConfig] {
        if demoToken != nil {
            return [ConnectionConfig(name: "studio", host: "127.0.0.1", port: 9200, enabled: true)]
        }
        return [ConnectionConfig(name: "studio", host: "127.0.0.1", port: 9200, enabled: true),
         ConnectionConfig(name: "build-box", host: "10.0.0.9", port: 9200, enabled: true),
         ConnectionConfig(name: "laptop", host: "10.0.0.10", port: 9200, enabled: false)]
    }

    /// A fresh suite with the three bookmarks saved and the migration already
    /// marked done, so `HubMigration` does not disable the second server.
    static func makeStores(keyPrefix: String, deviceId: String)
        -> (defaults: UserDefaults, bookmarks: SavedConnectionStore, tokens: Tokens, state: HubStateStore) {
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)
        let list = bookmarks()
        let store = SavedConnectionStore(key: "hub-seed.savedConnections", defaults: defaults)
        store.saveAll(list)
        let state = HubStateStore(keyPrefix: keyPrefix, deviceId: deviceId, defaults: defaults)
        state.markMigrated()
        return (defaults, store, Tokens(tokenId: list[0].id, borrowed: demoToken ?? borrowLoopbackToken()), state)
    }

    /// The first bookmark borrows the real token of the user's loopback bookmark
    /// when there is one — a made-up token would burn the local relay's auth
    /// budget (10 failures / 60 s blocks the IP). On a simulator there is
    /// usually none, so the first section renders authFailed; that is fine.
    private static func borrowLoopbackToken() -> String? {
        CodeRelayApp.savedConnections.loadAll()
            .first(where: { ["127.0.0.1", "localhost", "::1"].contains($0.host) })
            .flatMap { try? AuthManager.shared.loadToken(for: $0.id) }
    }
}
/// `CODERELAY_LOADING_PREVIEW=reconnecting` (with Cancel) or `=history`
/// (212 KB streaming): the loading sheet held up for a screenshot. The model's
/// 15 s stall timer still lowers it, so capture within that window.
@MainActor
enum LoadingSheetPreview {
    static var presentation: SessionLoadingPresentation? {
        switch ProcessInfo.processInfo.environment["CODERELAY_LOADING_PREVIEW"] {
        case "reconnecting":
            return SessionLoadingPresentation(loadPhase: nil, isRecovering: true, recoveryPhase: .authenticating,
                                              sessionName: "Mac Mini M6 Configuration", serverName: "TESSARION")
        case "history":
            return SessionLoadingPresentation(loadPhase: .loadingHistory(bytes: 212_000), isRecovering: false,
                                              recoveryPhase: .reconnecting,
                                              sessionName: "Mac Mini M6 Configuration", serverName: "TESSARION")
        default:
            return nil
        }
    }
}
#endif

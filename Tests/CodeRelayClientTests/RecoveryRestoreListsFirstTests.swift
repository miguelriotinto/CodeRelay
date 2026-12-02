import XCTest
@testable import CodeRelayClient
@testable import CodeRelayKit

/// Recovery after a reconnect must re-read the session list BEFORE it touches
/// the session on screen.
///
/// The reported bug: a device that was away (iOS backgrounded, Mac asleep)
/// while another device attached its on-screen session came back still showing
/// that session — and every other stale row. `restoreSession` resumed the
/// active session first; the server refused (the token no longer owns it), the
/// app-level error branch returned, and the list refresh that followed only
/// on success never ran. A takeover is precisely what that refresh is for.
@MainActor
final class RecoveryRestoreListsFirstTests: XCTestCase {

    private let taken = UUID()
    private let kept = UUID()

    /// Builds a coordinator showing `taken` (active) and `kept`, as it was
    /// before the device went away, then scripts the server as it is on return:
    /// `owned` for this token, `taken` now under another token.
    private func makeReturningDevice(owned: [SessionInfo]) async throws -> ScriptedCoordinator {
        let harness = try await ScriptedCoordinator.make(authenticated: true)
        let coordinator = harness.coordinator
        coordinator.reconcile(tokenScoped: [lossInfo(taken, state: .activeAttached), lossInfo(kept)])
        coordinator.activeSessionId = taken

        let all = [lossInfo(taken, token: "other", state: .activeAttached), lossInfo(kept)]
        let ownedIds = Set(owned.map(\.id))
        harness.conn.autoRespond = { message in
            switch message {
            case .authRequest:
                return .authSuccess(protocolVersion: 4, tokenId: "me")
            case .sessionList:
                return .sessionList(sessions: owned)
            case .sessionListAll:
                return .sessionListAll(sessions: all)
            case .sessionResume(let id, _, _, _):
                return ownedIds.contains(id)
                    ? .sessionResumed(sessionId: id)
                    : .error(code: 403, message: "Session belongs to another token")
            default:
                return nil
            }
        }
        return harness
    }

    func testRestoreAfterTakeoverOfActiveSessionRefreshesThePane() async throws {
        let harness = try await makeReturningDevice(owned: [lossInfo(kept)])
        let coordinator = harness.coordinator

        await coordinator.recoveryController.restoreSession(generation: 0, userInitiated: true)

        XCTAssertEqual(coordinator.activeSessions.map(\.id), [kept],
                       "the session another device took must leave the strip")
        XCTAssertNil(coordinator.activeSessionId,
                     "the pane must not keep showing a session this token no longer owns")
        XCTAssertFalse(coordinator.sessionAttachFailed,
                       "a takeover is not an attach failure")
        XCTAssertFalse(harness.conn.sentTypes.contains("session_resume"),
                       "never resume a session the fresh list says is gone: \(harness.conn.sentTypes)")
        XCTAssertEqual(harness.reports.items.flatMap(\.taken).map(\.id), [taken],
                       "the takeover is announced once")
    }

    func testRestoreReattachesActiveSessionStillOwnedAfterListing() async throws {
        let harness = try await makeReturningDevice(
            owned: [lossInfo(taken, state: .activeDetached), lossInfo(kept)])
        let coordinator = harness.coordinator

        await coordinator.recoveryController.restoreSession(generation: 0, userInitiated: true)

        XCTAssertEqual(coordinator.activeSessionId, taken, "an owned session stays on screen")
        let types = harness.conn.sentTypes
        let list = try XCTUnwrap(types.firstIndex(of: "session_list"), "\(types)")
        let resume = try XCTUnwrap(types.firstIndex(of: "session_resume"),
                                   "the new socket must be re-attached: \(types)")
        XCTAssertLessThan(list, resume, "list first, then re-attach: \(types)")
        XCTAssertTrue(harness.reports.items.isEmpty)
    }

    /// The alive-socket path (`.wake` handshake, no reconnect) must apply the
    /// same rule: a list that no longer carries the on-screen session clears it.
    func testWakeHandshakeDropsActiveSessionTheListNoLongerCarries() async throws {
        let harness = try await makeReturningDevice(owned: [lossInfo(kept)])
        let coordinator = harness.coordinator

        let ok = await coordinator.performHandshake(reason: .wake)

        XCTAssertTrue(ok)
        XCTAssertNil(coordinator.activeSessionId)
        XCTAssertEqual(coordinator.activeSessions.map(\.id), [kept])
        XCTAssertFalse(harness.conn.sentTypes.contains("session_resume"), "\(harness.conn.sentTypes)")
    }
}

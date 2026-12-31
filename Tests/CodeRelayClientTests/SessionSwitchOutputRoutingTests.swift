import XCTest
@testable import CodeRelayClient
@testable import CodeRelayKit

/// Terminal output is raw binary frames with no session id, so which session a
/// frame belongs to is decided only by what is attached on the wire when it was
/// sent. During a switch the previous session stays attached until the server
/// has handled `session_detach`.
///
/// The reported bug: at a plain shell prompt, every mouse movement typed
/// `35;37;72M…`. Claude Code re-sends its mouse-tracking enable
/// (`CSI ?1000h ?1002h ?1003h ?1006h`) on every focus-out report and on every
/// resize — exactly what a session switch away from it produces. The switch
/// re-pointed the socket's output at the incoming session BEFORE the awaited
/// detach, so that enable was fed to the incoming shell's emulator, which then
/// reported every mouse move to bash.
@MainActor
final class SessionSwitchOutputRoutingTests: XCTestCase {

    /// A view model that is laid out and forwarding live, recording what it is fed.
    private func liveViewModel(_ id: UUID, on coordinator: SharedSessionCoordinator,
                               into log: OutputLog) -> TerminalViewModel {
        let viewModel = TerminalViewModel(sessionId: id, connection: coordinator.connection)
        viewModel.onTerminalOutput = { log.bytes.append($0) }
        viewModel.terminalReady()
        return viewModel
    }

    func testOutputArrivingBeforeTheDetachReturnsNeverReachesTheIncomingSession() async throws {
        let scripted = try await ScriptedCoordinator.make()
        let coordinator = scripted.coordinator
        let agent = UUID(), shell = UUID()
        coordinator.reconcile(tokenScoped: [lossInfo(agent), lossInfo(shell)])

        // On screen: the agent session. The shell has a cached terminal, so the
        // switch to it skips the replay and feeds the emulator live.
        let agentLog = OutputLog(), shellLog = OutputLog()
        coordinator.terminalViewModels[agent] = liveViewModel(agent, on: coordinator, into: agentLog)
        coordinator.wireTerminalOutput(to: agent)
        coordinator.activeSessionId = agent
        coordinator.terminalViewModels[shell] = liveViewModel(shell, on: coordinator, into: shellLog)
        coordinator.registerLiveTerminal(for: shell, view: NSObject())

        // The server has not answered `session_detach` yet.
        scripted.conn.autoRespond = nil
        let switching = Task { await coordinator.switchToSession(id: shell) }
        await pollUntil("the detach to be on the wire") {
            scripted.conn.sentTypes.contains("session_detach")
        }
        XCTAssertEqual(coordinator.activeSessionId, shell, "the selection is published up front")

        // The agent, still attached, answers its focus-out with a mouse-tracking enable.
        let enable = Data("\u{1B}[?1000h\u{1B}[?1002h\u{1B}[?1003h\u{1B}[?1006h".utf8)
        coordinator.connection.onTerminalOutput?(enable)
        XCTAssertEqual(shellLog.joined, Data(),
                       "the previous session's output must not reach the incoming session")

        // Once the detach has returned, the socket's output is the incoming session's.
        scripted.conn.autoRespond = { message in
            switch message.typeString {
            case "session_resume": return .sessionResumed(sessionId: shell)
            case "session_list": return .sessionList(sessions: [lossInfo(agent), lossInfo(shell)])
            case "session_list_all": return .sessionListAll(sessions: [])
            default: return nil
            }
        }
        scripted.conn.deliver(.sessionDetached)
        _ = await switching.value

        let prompt = Data("$ ".utf8)
        coordinator.connection.onTerminalOutput?(prompt)
        XCTAssertEqual(shellLog.joined, prompt)
    }
}

@MainActor
private final class OutputLog {
    var bytes: [Data] = []
    var joined: Data { bytes.reduce(into: Data()) { $0.append($1) } }
}

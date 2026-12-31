import XCTest
import SwiftUI
import CodeRelayClient
// Module is c99-sanitized from PRODUCT_NAME "Code[Relay]" — see project.yml.
@testable import Code_Relay_

/// A replay must reach the emulator at the grid the pane really has.
///
/// The container is created only once a session is active (and again on every
/// cross-server switch), so its first `updateNSView` runs before SwiftUI has
/// given the host a size. A terminal view made there is SwiftTerm's default
/// 80×25. Feeding the buffered replay at that point painted a redraw the
/// program had drawn for the real width (the grid sent on the attach) into 80
/// columns: every word past column 80 was clamped to the last column and
/// wrapped, one per line, and nothing repainted it — the pane's later resize
/// matched the PTY, so the program got no SIGWINCH.
@MainActor
final class TerminalContainerReplayGridTests: XCTestCase {

    func testReplayBufferedBeforeTheHostHasASizeIsFedAtTheLaidOutGrid() throws {
        let config = ConnectionConfig(name: "studio", host: "127.0.0.1", port: 1)
        let coordinator = SessionCoordinator(config: config, token: "t",
                                             ownershipKeyPrefix: "mac.test.\(UUID().uuidString)")
        defer { coordinator.tearDown() }

        // The session's replay arrived and completed before any view existed —
        // the order the app log shows for an attach from another server.
        let id = UUID()
        let viewModel = TerminalViewModel(sessionId: id, connection: coordinator.connection)
        coordinator.terminalViewModels[id] = viewModel
        coordinator.activeSessionId = id
        viewModel.beginReplay()
        // What a program draws for a wide terminal: a word placed at column 120.
        viewModel.receiveOutput(Data("left\u{1B}[120Gright".utf8))
        viewModel.endReplay()

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1600, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(
            rootView: TerminalContainerView(coordinator: coordinator, fontSize: 12))
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))

        let cached = try XCTUnwrap(coordinator.cachedTerminalView(for: id) as? CachedTerminal)
        XCTAssertGreaterThan(cached.view.gridColumns, 150, "the pane is laid out wide")

        let first = cached.view.visibleLine(0)
        let second = cached.view.visibleLine(1)
        XCTAssertEqual(first.count, 124, "\"right\" sits at column 120, where the program put it")
        XCTAssertTrue(first.hasPrefix("left"))
        XCTAssertTrue(first.hasSuffix("right"))
        XCTAssertEqual(second, "", "nothing wrapped onto the next line")
    }
}

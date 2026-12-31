import XCTest
import SwiftUI
import UIKit
import SwiftTerm
import CodeRelayClient
@testable import CodeRelayApp

/// A replay must reach the emulator at the grid the pane really has.
///
/// The host is created only once a session is active (and again on every
/// cross-server switch), so its first `updateUIView` runs before SwiftUI has
/// given it a size. A terminal view made there is SwiftTerm's default 80×25.
/// Feeding the buffered replay at that point painted a redraw the program had
/// drawn for the real grid (the one sent on the attach) into the wrong one:
/// positions past the default grid were clamped, and nothing repainted it — the
/// pane's later resize matched the PTY, so the program got no SIGWINCH.
@MainActor
final class TerminalHostReplayGridTests: XCTestCase {

    func testReplayBufferedBeforeTheHostHasASizeIsFedAtTheLaidOutGrid() throws {
        let coordinator = SessionCoordinator(config: ConnectionConfig(name: "a", host: "127.0.0.1", port: 1),
                                             token: "t", ownershipKeyPrefix: "ios.test.\(UUID().uuidString)")
        defer { coordinator.tearDown() }

        // The session's replay arrived and completed before any view existed.
        let id = UUID()
        let viewModel = TerminalViewModel(sessionId: id, connection: coordinator.connection)
        coordinator.terminalViewModels[id] = viewModel
        coordinator.activeSessionId = id
        viewModel.beginReplay()
        // What a program draws for a wide terminal: a word placed at column 120.
        viewModel.receiveOutput(Data("left\u{1B}[120Gright".utf8))
        viewModel.endReplay()

        // A tiny font, so even a phone-width pane is wider than 124 columns.
        let root = TerminalHostView(coordinator: coordinator, fontSize: 3,
                                    isKeyboardVisible: .constant(false), onLeftEdgeSwipe: {}, deferFocus: true)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: root)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))

        let cached = try XCTUnwrap(coordinator.cachedTerminalView(for: id) as? CachedIOSTerminal)
        let terminal = cached.view.getTerminal()
        XCTAssertGreaterThan(terminal.cols, 124, "the pane is laid out wider than the replayed line")

        let first = terminal.getLine(row: 0)?.translateToString(trimRight: true) ?? ""
        let second = terminal.getLine(row: 1)?.translateToString(trimRight: true) ?? ""
        XCTAssertEqual(first.count, 124, "\"right\" sits at column 120, where the program put it")
        XCTAssertTrue(first.hasPrefix("left"))
        XCTAssertTrue(first.hasSuffix("right"))
        XCTAssertEqual(second, "", "nothing wrapped onto the next line")
    }
}

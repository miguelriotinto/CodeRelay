import XCTest
import Foundation
import NIO
import NIOPosix
import CodeRelayKit
@testable import CodeRelayServer
@testable import CodeRelayClient

/// Task 3 (Swift client wiring): `SessionController.createSession`'s new
/// `scrollbackBytes` parameter reaches the wire on `session_create`, and the
/// server's resolved value comes back on `session_created` — a real round
/// trip through a live server, now that Task 1 (protocol) and Task 2 (server
/// clamping) are merged. Split out like `AttachGridTests` rather than folded
/// into it: a different fixture concern (session creation, not attach/resume
/// grid). `MockPTYSession` is shared from `SessionManagerTestCase.swift`.
/// Excluded on Linux in `Package.swift` for the same reason as
/// `AttachGridTests` — it depends on `CodeRelayClient`, an Apple-only target.
final class SessionControllerScrollbackBytesTests: XCTestCase {

    private struct Fixture {
        let controller: SessionController
        let connection: RelayConnection
        let sessionManager: SessionManager
        let server: WebSocketServer
        let group: MultiThreadedEventLoopGroup
        let tempDir: URL

        @MainActor
        func teardown() {
            connection.disconnect()
            let server = self.server
            Task { try? await server.stop() }
            try? group.syncShutdownGracefully()
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    /// A running server with no sessions yet, plus an authenticated (but
    /// unattached) client connection to it.
    @MainActor
    private func makeFixture() async throws -> Fixture {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("WSIntegrationScrollbackBytes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)

        var config = RelayConfig.default
        config.wsPort = UInt16.random(in: 19_000..<20_000)
        config.adminPort = UInt16.random(in: 20_000..<21_000)

        let tokenStore = TokenStore(directory: tempDir)
        let (plaintext, tokenInfo) = try await tokenStore.create(label: "scrollback-bytes")
        _ = tokenInfo

        let sessionManager = SessionManager(
            config: config,
            tokenStore: tokenStore,
            ptyFactory: { id, cols, rows, scrollback in
                MockPTYSession(sessionId: id, cols: cols, rows: rows, scrollbackSize: scrollback)
            }
        )

        let server = WebSocketServer(
            group: group, config: config,
            sessionManager: sessionManager, tokenStore: tokenStore,
            pairingStore: PairingCodeStore(),
            identity: ServerIdentity(id: UUID(), name: "test-relay")
        )
        try await server.start()
        try? await Task.sleep(for: .milliseconds(100))

        let connection = RelayConnection()
        let controller = SessionController(connection: connection)
        let clientConfig = ConnectionConfig(name: "scrollback-bytes", host: "127.0.0.1", port: config.wsPort)

        try await connection.connect(config: clientConfig, token: plaintext)
        try await controller.authenticate(token: plaintext)

        return Fixture(
            controller: controller, connection: connection,
            sessionManager: sessionManager,
            server: server, group: group, tempDir: tempDir
        )
    }

    /// A value inside `RelayConfig.scrollbackOverrideRange` reaches the wire
    /// unchanged, comes back as-is on `session_created`, and is what the PTY
    /// was actually spawned with.
    @MainActor
    func testCreateSessionSendsScrollbackBytesAndRoundTripsIntoResponse() async throws {
        let f = try await makeFixture()
        defer { f.teardown() }

        var receivedScrollbackBytes: Int?
        var sawSessionCreated = false
        let subscription = f.connection.addServerMessageSubscriber { message in
            if case .sessionCreated(_, _, _, let scrollbackBytes) = message {
                sawSessionCreated = true
                receivedScrollbackBytes = scrollbackBytes
            }
        }
        defer { f.connection.removeSubscriber(subscription) }

        let newId = try await f.controller.createSession(name: "scrollback-test", scrollbackBytes: 750_000)
        try? await Task.sleep(for: .milliseconds(200))

        XCTAssertTrue(sawSessionCreated)
        XCTAssertEqual(receivedScrollbackBytes, 750_000,
                        "the requested scrollbackBytes must round-trip into session_created's response")

        let createdPTY = await f.sessionManager.ptySession(for: newId)
        let mockPTY = try XCTUnwrap(createdPTY as? MockPTYSession)
        XCTAssertEqual(mockPTY.spawnScrollbackSize, 750_000, "the PTY must be spawned with the requested size")
    }

    /// Omitting `scrollbackBytes` sends no field at all (the `nil` default),
    /// and the server falls through to its own configured default — Task 2's
    /// documented behaviour, pinned here from the client's side of the wire.
    @MainActor
    func testCreateSessionWithoutScrollbackBytesUsesServerDefault() async throws {
        let f = try await makeFixture()
        defer { f.teardown() }

        var receivedScrollbackBytes: Int?
        var sawSessionCreated = false
        let subscription = f.connection.addServerMessageSubscriber { message in
            if case .sessionCreated(_, _, _, let scrollbackBytes) = message {
                sawSessionCreated = true
                receivedScrollbackBytes = scrollbackBytes
            }
        }
        defer { f.connection.removeSubscriber(subscription) }

        let newId = try await f.controller.createSession(name: "scrollback-default-test")
        try? await Task.sleep(for: .milliseconds(200))

        XCTAssertTrue(sawSessionCreated)
        XCTAssertEqual(receivedScrollbackBytes, RelayConfig.default.scrollbackSize)

        let createdPTY = await f.sessionManager.ptySession(for: newId)
        let mockPTY = try XCTUnwrap(createdPTY as? MockPTYSession)
        XCTAssertEqual(mockPTY.spawnScrollbackSize, RelayConfig.default.scrollbackSize)
    }
}

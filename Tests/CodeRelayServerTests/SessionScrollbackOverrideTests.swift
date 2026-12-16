import XCTest
import Foundation
@testable import CodeRelayServer
@testable import CodeRelayKit

/// Coverage for `SessionManager.createSession`'s `scrollbackBytes` override:
/// a client-requested value is clamped into `RelayConfig.scrollbackOverrideRange`
/// (never rejected), and `nil` falls through to `config.scrollbackSize` UNCLAMPED
/// — the "accepted trade-off" documented on `RelayConfig.scrollbackOverrideRange`.
/// `MockPTYSession` is shared from `SessionManagerTestCase.swift`.
final class SessionScrollbackOverrideTests: SessionManagerTestCase {

    /// Returns the resolved `SessionInfo` plus the `MockPTYSession` the
    /// factory produced, so a test can assert both the reported value and
    /// what the PTY was actually spawned with.
    private func createAndFetchPTY(
        manager: SessionManager, tokenId: String, scrollbackBytes: Int?
    ) async throws -> (SessionInfo, MockPTYSession) {
        let info = try await manager.createSession(tokenId: tokenId, scrollbackBytes: scrollbackBytes)
        let (_, pty) = try await manager.attachSession(id: info.id, tokenId: tokenId)
        let mockPTY = try XCTUnwrap(pty as? MockPTYSession)
        return (info, mockPTY)
    }

    func testCreateSessionClampsScrollbackBelowMinimum() async throws {
        let (_, tokenInfo) = try await createTestToken()
        let manager = makeManager()

        let (info, mockPTY) = try await createAndFetchPTY(
            manager: manager, tokenId: tokenInfo.id, scrollbackBytes: 10)

        XCTAssertEqual(info.scrollbackBytes, 100_000)
        XCTAssertEqual(mockPTY.spawnScrollbackSize, 100_000)
    }

    func testCreateSessionClampsScrollbackAboveMaximum() async throws {
        let (_, tokenInfo) = try await createTestToken()
        let manager = makeManager()

        let (info, mockPTY) = try await createAndFetchPTY(
            manager: manager, tokenId: tokenInfo.id, scrollbackBytes: 10_000_000)

        XCTAssertEqual(info.scrollbackBytes, 2_000_000)
        XCTAssertEqual(mockPTY.spawnScrollbackSize, 2_000_000)
    }

    func testCreateSessionClampsNegativeAndZeroScrollback() async throws {
        let (_, tokenInfo) = try await createTestToken()
        let manager = makeManager()

        let (zeroInfo, zeroPTY) = try await createAndFetchPTY(
            manager: manager, tokenId: tokenInfo.id, scrollbackBytes: 0)
        XCTAssertEqual(zeroInfo.scrollbackBytes, 100_000)
        XCTAssertEqual(zeroPTY.spawnScrollbackSize, 100_000)

        let (negativeInfo, negativePTY) = try await createAndFetchPTY(
            manager: manager, tokenId: tokenInfo.id, scrollbackBytes: -5)
        XCTAssertEqual(negativeInfo.scrollbackBytes, 100_000)
        XCTAssertEqual(negativePTY.spawnScrollbackSize, 100_000)
    }

    func testCreateSessionWithinRangeIsUsedAsIs() async throws {
        let (_, tokenInfo) = try await createTestToken()
        let manager = makeManager()

        let (info, mockPTY) = try await createAndFetchPTY(
            manager: manager, tokenId: tokenInfo.id, scrollbackBytes: 750_000)

        XCTAssertEqual(info.scrollbackBytes, 750_000)
        XCTAssertEqual(mockPTY.spawnScrollbackSize, 750_000)
    }

    func testCreateSessionWithoutScrollbackBytesUsesConfigDefault() async throws {
        let (_, tokenInfo) = try await createTestToken()
        // Outside RelayConfig.scrollbackOverrideRange (100_000...2_000_000) on
        // both sides — the config default must NOT be clamped.
        let belowRangeConfig = RelayConfig(scrollbackSize: 50_000)
        let aboveRangeConfig = RelayConfig(scrollbackSize: 3_000_000)

        let belowManager = makeManager(config: belowRangeConfig)
        let (belowInfo, belowPTY) = try await createAndFetchPTY(
            manager: belowManager, tokenId: tokenInfo.id, scrollbackBytes: nil)
        XCTAssertEqual(belowInfo.scrollbackBytes, 50_000)
        XCTAssertEqual(belowPTY.spawnScrollbackSize, 50_000)

        let aboveManager = makeManager(config: aboveRangeConfig)
        let (aboveInfo, abovePTY) = try await createAndFetchPTY(
            manager: aboveManager, tokenId: tokenInfo.id, scrollbackBytes: nil)
        XCTAssertEqual(aboveInfo.scrollbackBytes, 3_000_000)
        XCTAssertEqual(abovePTY.spawnScrollbackSize, 3_000_000)
    }
}

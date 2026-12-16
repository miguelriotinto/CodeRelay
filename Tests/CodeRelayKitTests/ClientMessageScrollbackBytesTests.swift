import XCTest
@testable import CodeRelayKit

/// Tests for the optional `scrollbackBytes` field on `ClientMessage.sessionCreate`.
final class ClientMessageScrollbackBytesTests: ProtocolTestCase {

    func testSessionCreateRoundTripsWithScrollbackBytes() throws {
        let original = ClientMessage.sessionCreate(name: "dev", scrollbackBytes: 1_500_000)
        let envelope = MessageEnvelope.client(original)
        let data = try encoder.encode(envelope)
        let decoded = try decoder.decode(MessageEnvelope.self, from: data)
        guard case .client(.sessionCreate(_, _, _, let scrollbackBytes)) = decoded else {
            XCTFail("Expected sessionCreate"); return
        }
        XCTAssertEqual(scrollbackBytes, 1_500_000)
    }

    func testSessionCreateRoundTripsWithoutScrollbackBytes() throws {
        let original = ClientMessage.sessionCreate(name: "dev")
        let envelope = MessageEnvelope.client(original)
        let data = try encoder.encode(envelope)
        let decoded = try decoder.decode(MessageEnvelope.self, from: data)
        guard case .client(.sessionCreate(_, _, _, let scrollbackBytes)) = decoded else {
            XCTFail("Expected sessionCreate"); return
        }
        XCTAssertNil(scrollbackBytes)
    }

    func testLegacySessionCreateJSONWithoutScrollbackBytesDecodes() throws {
        let json = #"{"type":"session_create","payload":{"name":"legacy"}}"#
        let envelope = try decoder.decode(MessageEnvelope.self, from: Data(json.utf8))
        guard case .client(.sessionCreate(_, _, _, let scrollbackBytes)) = envelope else {
            XCTFail("Expected sessionCreate"); return
        }
        XCTAssertNil(scrollbackBytes)
    }
}

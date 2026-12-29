import XCTest
import CodeRelayKit
@testable import CodeRelayServer

/// A device's pasted image on a host with no clipboard: it must land in a
/// private file whose path can be pasted, and the folder must not grow forever.
final class PastedImageStoreTests: XCTestCase {
    private var dir: URL!

    override func setUp() {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PastedImageStoreTests-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private struct Clipboard: ClipboardService {
        let works: Bool
        func pasteImage(_ imageData: Data) -> Bool { works }
    }

    func testSaveWritesAPrivatePNGAndReturnsItsPath() throws {
        let path = try XCTUnwrap(PastedImageStore(directory: dir).save(Data([1, 2, 3])))
        XCTAssertTrue(path.hasPrefix(dir.path) && path.hasSuffix(".png"), path)
        XCTAssertEqual(FileManager.default.contents(atPath: path), Data([1, 2, 3]))
        let mode = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber)
        XCTAssertEqual(mode.intValue & 0o777, 0o600)
    }

    func testSaveDeletesPastesOlderThanADay() throws {
        let store = PastedImageStore(directory: dir)
        let old = try XCTUnwrap(store.save(Data([1])))
        let later = Date().addingTimeInterval(PastedImageStore.maxAge + 60)
        let fresh = try XCTUnwrap(store.save(Data([2]), now: later))
        XCTAssertFalse(FileManager.default.fileExists(atPath: old))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fresh))
    }

    func testFolderNeverHoldsMoreThanTheCap() throws {
        let store = PastedImageStore(directory: dir)
        for _ in 0..<(PastedImageStore.maxFiles + 5) { XCTAssertNotNil(store.save(Data([0]))) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, PastedImageStore.maxFiles)
    }

    func testUnwritableDirectoryIsAFailureNotACrash() {
        XCTAssertNil(PastedImageStore(directory: URL(fileURLWithPath: "/dev/null/pastes")).save(Data([1])))
    }

    func testAWorkingClipboardIsPreferredAndWritesNoFile() {
        let router = ImagePasteRouter(clipboard: Clipboard(works: true), store: PastedImageStore(directory: dir))
        XCTAssertEqual(router.deliver(Data([1])), .clipboard)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))
    }

    func testNoClipboardFallsBackToAFilePath() throws {
        let router = ImagePasteRouter(clipboard: Clipboard(works: false), store: PastedImageStore(directory: dir))
        guard case .file(let path) = router.deliver(Data([9])) else { return XCTFail("expected a file") }
        XCTAssertEqual(FileManager.default.contents(atPath: path), Data([9]))
    }

    func testNoClipboardAndNoWritableFolderFails() {
        let router = ImagePasteRouter(clipboard: Clipboard(works: false),
                                      store: PastedImageStore(directory: URL(fileURLWithPath: "/dev/null/pastes")))
        XCTAssertEqual(router.deliver(Data([1])), .failed)
    }

    func testAMockSessionGetsTheTextAsABracketedPaste() async {
        let pty = MockPTYSession(sessionId: UUID(), cols: 80, rows: 24, scrollbackSize: 1024)
        await pty.pasteText("/tmp/a.png")
        let written = await pty.recordedWrites()
        XCTAssertEqual(written, [Data("\u{1B}[200~/tmp/a.png\u{1B}[201~".utf8)])
    }
}

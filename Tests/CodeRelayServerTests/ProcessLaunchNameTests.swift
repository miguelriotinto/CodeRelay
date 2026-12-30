import XCTest
import CPTYShim
import CodeRelayKit
@testable import CodeRelayServer

/// An agent installed as a symlink to a file with another name (Claude Code's
/// native install: `claude` → `…/versions/2.1.358`) must still be recognised.
/// On Linux the kernel names the process after the resolved file, so only the
/// launch name (`argv[0]`) says "claude".
final class ProcessLaunchNameTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProcessLaunchNameTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private func argv0Name(_ pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: 256)
        guard relay_get_process_argv0_name(pid, &buf, 256) == 0 else { return nil }
        return String(cString: buf)
    }

    func testLaunchNameIsTheSymlinkNotTheFileItPointsAt() throws {
        let link = dir.appendingPathComponent("claude")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/bin/sleep"))
        let process = Process()
        process.executableURL = link
        process.arguments = ["30"]
        try process.run()
        defer { process.terminate(); process.waitUntilExit() }

        // exec may not have happened the instant run() returns.
        var name: String?
        for _ in 0..<200 {
            name = argv0Name(process.processIdentifier)
            if name == "claude" { break }
            usleep(5_000)
        }
        XCTAssertEqual(name, "claude")
        XCTAssertNotNil(name.flatMap(CodingAgent.matching(processName:)))
    }

    func testLaunchNameOfThisProcessIsReadable() {
        XCTAssertNotNil(argv0Name(getpid()))
    }

    func testLaunchNameFailsForAPidThatDoesNotExist() {
        XCTAssertNil(argv0Name(Int32.max - 7))
    }
}

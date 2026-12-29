import XCTest
@testable import CodeRelayCLI

/// `coderelay load` run through `PATH` has the bare word `coderelay` as
/// `argv[0]`; the binary's directory must still come out right.
final class CLIExecutableTests: XCTestCase {

    func testLoaderPathWinsOverABareCommandName() {
        XCTAssertEqual(CLIExecutable.resolve(executablePath: "/home/me/.local/bin/coderelay", argv0: "coderelay"),
                       "/home/me/.local/bin/coderelay")
    }

    func testAbsoluteArgvIsUsedWhenTheLoaderGivesNothing() {
        XCTAssertEqual(CLIExecutable.resolve(executablePath: nil, argv0: "/usr/bin/coderelay"), "/usr/bin/coderelay")
    }

    func testRelativeArgvIsResolvedAgainstTheWorkingDirectory() {
        XCTAssertEqual(CLIExecutable.resolve(executablePath: nil, argv0: ".build/debug/coderelay",
                                             workingDirectory: "/src/CodeRelay"),
                       "/src/CodeRelay/.build/debug/coderelay")
    }

    func testTheRunningBinaryResolvesToAnAbsolutePath() {
        XCTAssertTrue(CLIExecutable.path.hasPrefix("/"), CLIExecutable.path)
    }
}

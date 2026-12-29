import XCTest
@testable import CodeRelayCLI

final class ServiceManagerDetectorTests: XCTestCase {

    private func detector(brew: Bool, agent: Bool, binary: String = "/opt/homebrew/bin/coderelay")
        -> ServiceManagerDetector {
        ServiceManagerDetector(homebrewPlistExists: brew, launchAgentPlistExists: agent, binaryPath: binary)
    }

    // MARK: - Owner resolution

    func testOwnerIsHomebrewWhenOnlyBrewPlistPresent() {
        XCTAssertEqual(detector(brew: true, agent: false).owner, .homebrew)
    }

    func testOwnerIsLaunchAgentWhenOnlyCLIPlistPresent() {
        XCTAssertEqual(detector(brew: false, agent: true).owner, .launchAgent)
    }

    func testOwnerIsBothWhenTwoManagersPresent() {
        XCTAssertEqual(detector(brew: true, agent: true).owner, .both)
    }

    func testOwnerIsNoneWhenNoPlistPresent() {
        XCTAssertEqual(detector(brew: false, agent: false).owner, .none)
    }

    // MARK: - Installer hint

    func testInstalledViaHomebrewForAppleSiliconPrefix() {
        XCTAssertTrue(detector(brew: false, agent: false, binary: "/opt/homebrew/bin/coderelay").installedViaHomebrew)
    }

    func testInstalledViaHomebrewForIntelPrefix() {
        XCTAssertTrue(detector(brew: false, agent: false, binary: "/usr/local/bin/coderelay").installedViaHomebrew)
    }

    func testLocalBuildIsNotHomebrew() {
        XCTAssertFalse(detector(brew: false, agent: false, binary: "/Users/me/CodeRelay/.build/debug/coderelay").installedViaHomebrew)
    }

    // MARK: - Correct command per owner

    func testHomebrewOwnerYieldsBrewCommands() {
        let d = detector(brew: true, agent: false)
        XCTAssertEqual(d.startCommand(), "brew services start coderelay")
        XCTAssertEqual(d.stopCommand(), "brew services stop coderelay")
        XCTAssertEqual(d.restartCommand(), "brew services restart coderelay")
    }

    func testLaunchAgentOwnerYieldsCLICommands() {
        let d = detector(brew: false, agent: true)
        XCTAssertEqual(d.startCommand(), "coderelay start")
        XCTAssertEqual(d.stopCommand(), "coderelay stop")
        XCTAssertEqual(d.restartCommand(), "coderelay restart")
    }

    // MARK: - Nudges

    func testStartStopRestartAreNudgedUnderHomebrew() {
        let d = detector(brew: true, agent: false)
        for verb in [ServiceVerb.start, .stop, .restart] {
            let nudge = d.nudge(for: verb)
            XCTAssertNotNil(nudge, "\(verb) should be nudged under Homebrew")
            XCTAssertTrue(nudge!.contains("brew services"), "nudge should name the right tool: \(nudge!)")
        }
    }

    func testNoNudgeUnderLaunchAgentOwnership() {
        let d = detector(brew: false, agent: true)
        for verb in [ServiceVerb.start, .stop, .restart, .load, .unload] {
            XCTAssertNil(d.nudge(for: verb), "\(verb) is this manager's own command")
        }
    }

    func testLoadIsNudgedUnderHomebrewToAvoidASecondManager() {
        let nudge = detector(brew: true, agent: false).nudge(for: .load)
        XCTAssertNotNil(nudge)
        XCTAssertTrue(nudge!.contains("brew services start coderelay"), nudge!)
    }

    func testLoadIsNotNudgedOnAFreshMachine() {
        XCTAssertNil(detector(brew: false, agent: false).nudge(for: .load))
    }

    func testBothManagersProduceAWarningForStartStopRestart() {
        let d = detector(brew: true, agent: true)
        for verb in [ServiceVerb.start, .stop, .restart] {
            let nudge = d.nudge(for: verb)
            XCTAssertNotNil(nudge, "\(verb) should warn when two managers exist")
            XCTAssertTrue(nudge!.lowercased().contains("two"), nudge!)
        }
    }

    func testBothManagersAllowUnloadToProced() {
        let d = detector(brew: true, agent: true)
        // .unload is the remedy for the .both situation — it must not block itself.
        XCTAssertNil(d.nudge(for: .unload), "unload must be able to remove the CLI-managed agent")
    }

    func testStartOnFreshMachineNudgesTowardSetup() {
        let nudge = detector(brew: false, agent: false, binary: "/Users/me/CodeRelay/.build/debug/coderelay").nudge(for: .start)
        XCTAssertNotNil(nudge)
        XCTAssertTrue(nudge!.contains("coderelay setup"), nudge!)
    }

    // MARK: - Homebrew label compatibility (sh.brew. and legacy homebrew.mxcl.)

    func testCurrentHomebrewLabelIsRecognised() {
        // The current Homebrew label prefix is sh.brew.
        let d = ServiceManagerDetector(
            homebrewPlistExists: true,
            homebrewPlistName: "sh.brew.coderelay.plist",
            launchAgentPlistExists: false,
            binaryPath: "/opt/homebrew/bin/coderelay"
        )
        XCTAssertEqual(d.owner, .homebrew)
        XCTAssertEqual(d.startCommand(), "brew services start coderelay")
    }

    func testLegacyHomebrewLabelIsStillRecognised() {
        // Older Homebrew installs may still have homebrew.mxcl. labels.
        let d = ServiceManagerDetector(
            homebrewPlistExists: true,
            homebrewPlistName: "homebrew.mxcl.coderelay.plist",
            launchAgentPlistExists: false,
            binaryPath: "/opt/homebrew/bin/coderelay"
        )
        XCTAssertEqual(d.owner, .homebrew)
        XCTAssertEqual(d.startCommand(), "brew services start coderelay")
    }

    func testCurrentHomebrewPlusAgentIsBoth() {
        // Current Homebrew label + CLI agent = two-manager hazard.
        let d = ServiceManagerDetector(
            homebrewPlistExists: true,
            homebrewPlistName: "sh.brew.coderelay.plist",
            launchAgentPlistExists: true,
            binaryPath: "/opt/homebrew/bin/coderelay"
        )
        XCTAssertEqual(d.owner, .both)
    }

    func testLegacyHomebrewPlusAgentIsBoth() {
        // Legacy Homebrew label + CLI agent = two-manager hazard.
        let d = ServiceManagerDetector(
            homebrewPlistExists: true,
            homebrewPlistName: "homebrew.mxcl.coderelay.plist",
            launchAgentPlistExists: true,
            binaryPath: "/opt/homebrew/bin/coderelay"
        )
        XCTAssertEqual(d.owner, .both)
    }

    // MARK: - Formula name

    func testRenamedFormulaLabelIsRecognisedFirst() {
        XCTAssertEqual(ServiceManagerDetector.homebrewPlistNames.first, "sh.brew.coderelay.plist")
        XCTAssertEqual(ServiceManagerDetector.homebrewPlistNames.last, "homebrew.mxcl.coderelay.plist")
    }

    func testRenamedFormulaLabelYieldsCoderelayCommands() {
        let d = ServiceManagerDetector(
            homebrewPlistExists: true,
            homebrewPlistName: "sh.brew.coderelay.plist",
            launchAgentPlistExists: false,
            binaryPath: "/opt/homebrew/bin/coderelay"
        )
        XCTAssertEqual(d.owner, .homebrew)
        XCTAssertEqual(d.restartCommand(), "brew services restart coderelay")
        XCTAssertTrue(d.nudge(for: .stop)!.contains("brew services stop coderelay"))
    }

    func testFreshHomebrewMachineIsPointedAtTheNewFormula() {
        let nudge = detector(brew: false, agent: false).nudge(for: .start)
        XCTAssertTrue(nudge!.contains("brew services start coderelay"), nudge!)
    }
}

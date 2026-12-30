import XCTest
import CPTYShim

/// The server ignores SIGCHLD and SIGPIPE. An ignored signal is inherited
/// across exec and a shell cannot reset one it started with, so a session's
/// programs used to run without SIGCHLD (apt: "waitpid: No child processes").
/// The PTY child must start with default dispositions and an empty mask.
final class PTYChildSignalTests: XCTestCase {

    func testChildStartsWithDefaultDispositionsWhateverTheServerIgnores() throws {
        let checked: [Int32] = [SIGCHLD, SIGPIPE, SIGINT, SIGTERM, SIGHUP]
        let previous = checked.map { signal($0, SIG_IGN) }
        var blockChld = sigset_t()
        sigemptyset(&blockChld); sigaddset(&blockChld, SIGUSR1)
        var oldMask = sigset_t()
        sigprocmask(SIG_BLOCK, &blockChld, &oldMask)
        defer {
            for (sig, handler) in zip(checked, previous) { signal(sig, handler) }
            sigprocmask(SIG_SETMASK, &oldMask, nil)
        }

        var master: Int32 = -1
        var ws = winsize(ws_row: 24, ws_col: 80, ws_xpixel: 0, ws_ypixel: 0)
        let pid = relay_forkpty(&master, &ws)
        XCTAssertGreaterThanOrEqual(pid, 0)

        if pid == 0 {
            // Child: C calls only. One byte per signal — 'D' default, 'I' not —
            // then 'U'/'B' for whether SIGUSR1 is unblocked.
            var report = [UInt8]()
            for sig in [SIGCHLD, SIGPIPE, SIGINT, SIGTERM, SIGHUP] {
                var current = sigaction()
                sigaction(sig, nil, &current)
                // SIG_DFL is the null handler on both platforms; C function
                // pointers are not Equatable in Swift, so compare the bits.
                #if os(Linux)
                let isDefault = unsafeBitCast(current.__sigaction_handler.sa_handler, to: Int.self) == 0
                #else
                let isDefault = unsafeBitCast(current.__sigaction_u.__sa_handler, to: Int.self) == 0
                #endif
                report.append(isDefault ? UInt8(ascii: "D") : UInt8(ascii: "I"))
            }
            var mask = sigset_t()
            sigprocmask(SIG_SETMASK, nil, &mask)
            report.append(sigismember(&mask, SIGUSR1) == 1 ? UInt8(ascii: "B") : UInt8(ascii: "U"))
            report.append(UInt8(ascii: "\n"))
            _ = write(STDOUT_FILENO, report, report.count)
            usleep(200_000)
            _exit(0)
        }

        defer { close(master) }
        var collected = [UInt8]()
        var buffer = [UInt8](repeating: 0, count: 64)
        let deadline = Date().addingTimeInterval(5)
        while collected.count < 6, Date() < deadline {
            var fds = pollfd(fd: master, events: Int16(POLLIN), revents: 0)
            guard poll(&fds, 1, 200) > 0 else { continue }
            let n = read(master, &buffer, buffer.count)
            if n <= 0 { break }
            collected.append(contentsOf: buffer[0..<n])
        }
        XCTAssertEqual(String(decoding: collected.prefix(6), as: UTF8.self), "DDDDDU")
    }
}

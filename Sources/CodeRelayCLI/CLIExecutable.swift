import Foundation

/// Where this CLI binary actually lives on disk.
///
/// `CommandLine.arguments[0]` is whatever the shell passed: the bare word
/// `coderelay` when the command is found through `PATH`. Taking its directory
/// then yields nothing useful, so `load` missed the server sitting next to the
/// CLI and wrote a unit for a fallback path that did not exist, and the
/// Homebrew-prefix check and the bundled hook lookup failed the same way.
enum CLIExecutable {
    /// Absolute path of the running binary.
    static var path: String {
        resolve(executablePath: Bundle.main.executablePath, argv0: CommandLine.arguments.first)
    }

    /// Directory holding the running binary.
    static var directory: URL {
        URL(fileURLWithPath: path).deletingLastPathComponent()
    }

    /// The loader's answer when it has one (`/proc/self/exe` on Linux, dyld on
    /// macOS), else `argv0` made absolute against the working directory.
    static func resolve(executablePath: String?, argv0: String?,
                        workingDirectory: String = FileManager.default.currentDirectoryPath) -> String {
        if let executablePath, executablePath.hasPrefix("/") { return executablePath }
        let fallback = argv0 ?? ""
        if fallback.hasPrefix("/") || fallback.isEmpty { return fallback }
        return URL(fileURLWithPath: workingDirectory).appendingPathComponent(fallback).standardizedFileURL.path
    }
}
